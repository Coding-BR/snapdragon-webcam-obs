package com.codingbr.snapdragonweblab.transport.video

import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.EGLExt
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** Bridges MediaCodec's decoder surface to the preview and StreamPack's encoder surface. */
class EglFrameBridge(
    private val onError: (Throwable) -> Unit,
    private val onDecodedFrame: (Long, Long, Int, Int) -> Unit = { _, _, _, _ -> },
    private val onDecodedFps: (Double, Long) -> Unit = { _, _ -> },
    private val onEncoderFrameSubmitted: (Long, Long, Int, Int) -> Unit = { _, _, _, _ -> },
    private val onPreviewFrameSubmitted: (Long, Long, Int, Int) -> Unit = { _, _, _, _ -> },
    private val onNonMonotonicFrameTimestamp: (Long, Long, Long, Int, Int) -> Unit = { _, _, _, _, _ -> },
    private val onFrameTimingSnapshot: (FrameTimingSnapshot, Long) -> Unit = { _, _ -> },
) : SurfaceTexture.OnFrameAvailableListener {
    private val renderThread = HandlerThread("snapdragon-frame-bridge").apply { start() }
    private val handler = Handler(renderThread.looper)

    @Volatile
    var decoderSurface: Surface? = null
        private set

    private var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var context: EGLContext = EGL14.EGL_NO_CONTEXT
    private var config: EGLConfig? = null
    private var decoderTexture: SurfaceTexture? = null
    private var textureId = 0
    private var program = 0
    private var encoderTarget: Target? = null
    private var previewTarget: Target? = null
    private var pendingPreview: TargetRequest? = null
    private var frameWidth = DEFAULT_WIDTH
    private var frameHeight = DEFAULT_HEIGHT
    private var textureMatrix = FloatArray(16)
    private val positionBuffer = floatBuffer(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
    private val coordinateBuffer = floatBuffer(floatArrayOf(0f, 0f, 1f, 0f, 0f, 1f, 1f, 1f))
    private var positionLocation = -1
    private var textureLocation = -1
    private var matrixLocation = -1
    private var imageAdjustmentsLocation = -1
    private var bypassLocation = -1
    private var imageAdjustments = ImageAdjustments.ORIGINAL
    private var decodedFrameCount = 0L
    private var lastFrameTimestampNs: Long? = null
    private var lastFrameArrivalElapsedNs: Long? = null
    private var nonMonotonicTimestampCount = 0L
    private var fpsWindowStartNs = 0L
    private var fpsWindowFrameCount = 0L
    private var timingWindowStartNs = 0L
    private val textureUpdateTimings = TimingSamples()
    private val decoderCadenceVariations = TimingSamples()
    private val encoderSubmitTimings = TimingSamples()
    private val previewSubmitTimings = TimingSamples()
    private var encoderFrameSubmittedCount = 0L
    private var previewFrameSubmittedCount = 0L

    fun initialize(onReady: (Surface) -> Unit) {
        handler.post {
            try {
                createEglContext()
                createDecoderSurface()
                pendingPreview?.let(::attachPreview)
                onReady(checkNotNull(decoderSurface))
            } catch (error: Throwable) {
                onError(error)
            }
        }
    }

    fun configure(width: Int, height: Int) {
        if (width <= 0 || height <= 0) return
        handler.post {
            frameWidth = width
            frameHeight = height
            decoderTexture?.setDefaultBufferSize(width, height)
            encoderTarget = encoderTarget?.copy(width = width, height = height)
        }
    }

    fun setImageAdjustments(adjustments: ImageAdjustments) {
        handler.post { imageAdjustments = adjustments }
    }

    fun setPreviewSurface(surface: Surface?, width: Int = 0, height: Int = 0) {
        handler.post {
            destroyTarget(previewTarget)
            previewTarget = null
            previewFrameSubmittedCount = 0L
            if (surface == null || !surface.isValid) {
                pendingPreview = null
            } else {
                val request = TargetRequest(
                    surface,
                    width.takeIf { it > 0 } ?: frameWidth,
                    height.takeIf { it > 0 } ?: frameHeight,
                )
                if (display == EGL14.EGL_NO_DISPLAY) {
                    pendingPreview = request
                } else {
                    attachPreview(request)
                }
            }
        }
    }

    suspend fun setEncoderSurface(surface: Surface?) {
        onRenderThread {
            destroyTarget(encoderTarget)
            encoderFrameSubmittedCount = 0L
            encoderTarget = if (surface != null && surface.isValid) {
                createTarget(surface, frameWidth, frameHeight, presentationTimeEnabled = true)
            } else {
                null
            }
        }
    }

    override fun onFrameAvailable(surfaceTexture: SurfaceTexture) {
        if (surfaceTexture !== decoderTexture) return
        try {
            val textureUpdateStartedNs = SystemClock.elapsedRealtimeNanos()
            surfaceTexture.updateTexImage()
            surfaceTexture.getTransformMatrix(textureMatrix)
            val timestampNs = surfaceTexture.timestamp
            val previousTimestampNs = lastFrameTimestampNs
            val timestampIsMonotonic = previousTimestampNs == null || timestampNs > previousTimestampNs
            if (!timestampIsMonotonic) {
                nonMonotonicTimestampCount++
                onNonMonotonicFrameTimestamp(
                    nonMonotonicTimestampCount,
                    timestampNs,
                    checkNotNull(previousTimestampNs),
                    frameWidth,
                    frameHeight,
                )
            }
            val observedElapsedNs = SystemClock.elapsedRealtimeNanos()
            if (timestampIsMonotonic && timestampNs > 0L) {
                val previousArrivalNs = lastFrameArrivalElapsedNs
                if (previousTimestampNs != null && previousArrivalNs != null) {
                    val presentationIntervalNs = timestampNs - previousTimestampNs
                    val arrivalIntervalNs = observedElapsedNs - previousArrivalNs
                    if (presentationIntervalNs in MIN_CADENCE_INTERVAL_NS..MAX_CADENCE_INTERVAL_NS &&
                        arrivalIntervalNs in MIN_CADENCE_INTERVAL_NS..MAX_CADENCE_INTERVAL_NS
                    ) {
                        decoderCadenceVariations.add(kotlin.math.abs(arrivalIntervalNs - presentationIntervalNs))
                    }
                }
                lastFrameTimestampNs = timestampNs
                lastFrameArrivalElapsedNs = observedElapsedNs
            }
            textureUpdateTimings.add(observedElapsedNs - textureUpdateStartedNs)
            decodedFrameCount++
            if (fpsWindowStartNs == 0L) {
                fpsWindowStartNs = observedElapsedNs
                fpsWindowFrameCount = 1L
            } else {
                fpsWindowFrameCount++
                val elapsedNs = observedElapsedNs - fpsWindowStartNs
                if (elapsedNs >= FPS_SAMPLE_INTERVAL_NS) {
                    val frameIntervals = (fpsWindowFrameCount - 1L).coerceAtLeast(0L)
                    val fps = frameIntervals.toDouble() * NANOS_PER_SECOND / elapsedNs.toDouble()
                    onDecodedFps(fps, observedElapsedNs)
                    fpsWindowStartNs = observedElapsedNs
                    fpsWindowFrameCount = 1L
                }
            }
            if (decodedFrameCount == 1L || decodedFrameCount % 60L == 0L) {
                Log.i(TAG, "decoded_frames=$decodedFrameCount timestamp_ns=$timestampNs observed_elapsed_ns=$observedElapsedNs size=${frameWidth}x$frameHeight")
                onDecodedFrame(decodedFrameCount, timestampNs, frameWidth, frameHeight)
            }
            // A duplicate/regressing presentation timestamp cannot form a valid encoder timeline.
            // Keep the preview current, but do not submit that frame to the encoder.
            val encoderSubmitNs = if (timestampIsMonotonic) drawTarget(encoderTarget, timestampNs) else 0L
            if (encoderSubmitNs > 0L) encoderSubmitTimings.add(encoderSubmitNs)
            val previewSubmitNs = drawTarget(previewTarget, timestampNs)
            if (previewSubmitNs > 0L) previewSubmitTimings.add(previewSubmitNs)
            reportFrameTimingIfDue(observedElapsedNs)
        } catch (error: Throwable) {
            onError(error)
        }
    }

    fun resetFpsWindow() {
        handler.post {
            fpsWindowStartNs = 0L
            fpsWindowFrameCount = 0L
            lastFrameTimestampNs = null
            lastFrameArrivalElapsedNs = null
            nonMonotonicTimestampCount = 0L
            timingWindowStartNs = 0L
            textureUpdateTimings.clear()
            decoderCadenceVariations.clear()
            encoderSubmitTimings.clear()
            previewSubmitTimings.clear()
        }
    }

    fun release() {
        handler.post {
            try {
                destroyTarget(encoderTarget)
                destroyTarget(previewTarget)
                encoderTarget = null
                previewTarget = null
                pendingPreview = null
                decoderSurface?.release()
                decoderSurface = null
                decoderTexture?.release()
                decoderTexture = null
                if (program != 0) GLES20.glDeleteProgram(program)
                if (textureId != 0) GLES20.glDeleteTextures(1, intArrayOf(textureId), 0)
                if (display != EGL14.EGL_NO_DISPLAY) {
                    EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                    if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
                    EGL14.eglTerminate(display)
                }
            } catch (error: Throwable) {
                onError(error)
            } finally {
                renderThread.quitSafely()
            }
        }
    }

    private suspend fun onRenderThread(action: () -> Unit) = suspendCancellableCoroutine { continuation ->
        val accepted = handler.post {
            try {
                action()
                if (continuation.isActive) continuation.resume(Unit)
            } catch (error: Throwable) {
                if (continuation.isActive) continuation.resumeWithException(error)
            }
        }
        if (!accepted && continuation.isActive) {
            continuation.resumeWithException(IllegalStateException("Video render thread is stopping"))
        }
    }

    private fun createEglContext() {
        display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(display != EGL14.EGL_NO_DISPLAY) { "No EGL display" }
        val versions = IntArray(2)
        check(EGL14.eglInitialize(display, versions, 0, versions, 1)) { "Could not initialize EGL" }

        val attributes = intArrayOf(
            EGL14.EGL_RED_SIZE, 8,
            EGL14.EGL_GREEN_SIZE, 8,
            EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT,
            EGL_RECORDABLE_ANDROID, 1,
            EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val count = IntArray(1)
        check(EGL14.eglChooseConfig(display, attributes, 0, configs, 0, 1, count, 0) && count[0] == 1) {
            "No recordable EGL configuration"
        }
        config = checkNotNull(configs[0])
        context = EGL14.eglCreateContext(
            display,
            config,
            EGL14.EGL_NO_CONTEXT,
            intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE),
            0,
        )
        check(context != EGL14.EGL_NO_CONTEXT) { "Could not create EGL context" }
        check(EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, context)) {
            "Could not make EGL context current"
        }
        createProgram()
    }

    private fun createDecoderSurface() {
        val ids = IntArray(1)
        GLES20.glGenTextures(1, ids, 0)
        textureId = ids[0]
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)

        decoderTexture = SurfaceTexture(textureId).apply {
            setDefaultBufferSize(frameWidth, frameHeight)
            setOnFrameAvailableListener(this@EglFrameBridge, handler)
        }
        decoderSurface = Surface(checkNotNull(decoderTexture))
    }

    private fun createTarget(
        surface: Surface,
        width: Int,
        height: Int,
        presentationTimeEnabled: Boolean,
    ): Target {
        val targetSurface = EGL14.eglCreateWindowSurface(
            display,
            checkNotNull(config),
            surface,
            intArrayOf(EGL14.EGL_NONE),
            0,
        )
        check(targetSurface != EGL14.EGL_NO_SURFACE) { "Could not attach EGL output surface" }
        return Target(surface, targetSurface, width, height, presentationTimeEnabled)
    }

    private fun attachPreview(request: TargetRequest) {
        pendingPreview = null
        previewTarget = createTarget(request.surface, request.width, request.height, presentationTimeEnabled = false)
    }

    private fun destroyTarget(target: Target?) {
        if (target != null && target.eglSurface != EGL14.EGL_NO_SURFACE && display != EGL14.EGL_NO_DISPLAY) {
            EGL14.eglDestroySurface(display, target.eglSurface)
        }
    }

    private fun drawTarget(target: Target?, timestampNs: Long): Long {
        if (target == null || !target.surface.isValid) return 0L
        val startedNs = SystemClock.elapsedRealtimeNanos()
        check(EGL14.eglMakeCurrent(display, target.eglSurface, target.eglSurface, context)) {
            "Could not activate EGL output surface"
        }
        GLES20.glViewport(0, 0, target.width, target.height)
        GLES20.glClearColor(0f, 0f, 0f, 1f)
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        GLES20.glUseProgram(program)
        GLES20.glUniform4f(
            imageAdjustmentsLocation,
            imageAdjustments.brightness,
            imageAdjustments.contrast,
            imageAdjustments.saturation,
            imageAdjustments.gamma,
        )
        GLES20.glUniform1f(bypassLocation, if (imageAdjustments.bypass) 1f else 0f)

        positionBuffer.position(0)
        coordinateBuffer.position(0)
        GLES20.glEnableVertexAttribArray(positionLocation)
        GLES20.glVertexAttribPointer(positionLocation, 2, GLES20.GL_FLOAT, false, 0, positionBuffer)
        GLES20.glEnableVertexAttribArray(textureLocation)
        GLES20.glVertexAttribPointer(textureLocation, 2, GLES20.GL_FLOAT, false, 0, coordinateBuffer)
        GLES20.glUniformMatrix4fv(matrixLocation, 1, false, textureMatrix, 0)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(positionLocation)
        GLES20.glDisableVertexAttribArray(textureLocation)

        if (target.presentationTimeEnabled) {
            check(EGLExt.eglPresentationTimeANDROID(display, target.eglSurface, timestampNs)) {
                "Could not assign encoder presentation timestamp"
            }
        }
        check(EGL14.eglSwapBuffers(display, target.eglSurface)) { "Could not submit video frame" }
        val elapsedNs = SystemClock.elapsedRealtimeNanos() - startedNs
        if (target.presentationTimeEnabled) {
            encoderFrameSubmittedCount++
            if (encoderFrameSubmittedCount == 1L || encoderFrameSubmittedCount % 60L == 0L) {
                onEncoderFrameSubmitted(encoderFrameSubmittedCount, timestampNs, target.width, target.height)
            }
        } else {
            previewFrameSubmittedCount++
            if (previewFrameSubmittedCount == 1L || previewFrameSubmittedCount % 60L == 0L) {
                onPreviewFrameSubmitted(previewFrameSubmittedCount, timestampNs, target.width, target.height)
            }
        }
        return elapsedNs
    }

    private fun reportFrameTimingIfDue(nowNs: Long) {
        if (timingWindowStartNs == 0L) {
            timingWindowStartNs = nowNs
            return
        }
        if (nowNs - timingWindowStartNs < FPS_SAMPLE_INTERVAL_NS) return
        onFrameTimingSnapshot(
            FrameTimingSnapshot(
                textureUpdate = textureUpdateTimings.snapshot(),
                decoderCadenceVariation = decoderCadenceVariations.snapshot(),
                encoderSubmit = encoderSubmitTimings.snapshot(),
                previewSubmit = previewSubmitTimings.snapshot(),
            ),
            nowNs,
        )
        timingWindowStartNs = nowNs
        textureUpdateTimings.clear()
        decoderCadenceVariations.clear()
        encoderSubmitTimings.clear()
        previewSubmitTimings.clear()
    }

    private class TimingSamples {
        private val values = LongArray(MAX_TIMING_SAMPLES)
        private var count = 0
        private var nextIndex = 0

        fun add(valueNs: Long) {
            values[nextIndex] = valueNs.coerceAtLeast(0L)
            nextIndex = (nextIndex + 1) % values.size
            count = (count + 1).coerceAtMost(values.size)
        }

        fun snapshot(): TimingPercentiles {
            if (count == 0) return TimingPercentiles(sampleCount = 0)
            val sorted = values.copyOf(count)
            sorted.sort()
            return TimingPercentiles(
                sampleCount = count,
                p50Ms = percentile(sorted, 0.50),
                p95Ms = percentile(sorted, 0.95),
                p99Ms = percentile(sorted, 0.99),
            )
        }

        fun clear() {
            count = 0
            nextIndex = 0
        }

        private fun percentile(sorted: LongArray, fraction: Double): Double {
            val index = kotlin.math.ceil((sorted.lastIndex * fraction)).toInt()
            return sorted[index] / NANOS_PER_MILLISECOND
        }
    }

    private fun createProgram() {
        val vertex = compileShader(
            GLES20.GL_VERTEX_SHADER,
            """
                attribute vec4 aPosition;
                attribute vec4 aTextureCoordinate;
                uniform mat4 uTextureMatrix;
                varying vec2 vTextureCoordinate;
                void main() {
                    gl_Position = aPosition;
                    vTextureCoordinate = (uTextureMatrix * aTextureCoordinate).xy;
                }
            """.trimIndent(),
        )
        val fragment = compileShader(
            GLES20.GL_FRAGMENT_SHADER,
            """
                #extension GL_OES_EGL_image_external : require
                precision mediump float;
                uniform samplerExternalOES uTexture;
                uniform vec4 uImageAdjustments;
                uniform float uBypass;
                varying vec2 vTextureCoordinate;
                void main() {
                    vec4 source = texture2D(uTexture, vTextureCoordinate);
                    if (uBypass > 0.5) {
                        gl_FragColor = source;
                    } else {
                        vec3 color = (source.rgb - vec3(0.5)) * uImageAdjustments.y +
                            vec3(0.5 + uImageAdjustments.x);
                        float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
                        color = mix(vec3(luminance), color, uImageAdjustments.z);
                        color = pow(clamp(color, 0.0, 1.0), vec3(1.0 / uImageAdjustments.w));
                        gl_FragColor = vec4(clamp(color, 0.0, 1.0), source.a);
                    }
                }
            """.trimIndent(),
        )
        program = GLES20.glCreateProgram()
        GLES20.glAttachShader(program, vertex)
        GLES20.glAttachShader(program, fragment)
        GLES20.glLinkProgram(program)
        val linked = IntArray(1)
        GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linked, 0)
        check(linked[0] == GLES20.GL_TRUE) { "Could not link EGL frame shader: ${GLES20.glGetProgramInfoLog(program)}" }
        GLES20.glDeleteShader(vertex)
        GLES20.glDeleteShader(fragment)
        positionLocation = GLES20.glGetAttribLocation(program, "aPosition")
        textureLocation = GLES20.glGetAttribLocation(program, "aTextureCoordinate")
        matrixLocation = GLES20.glGetUniformLocation(program, "uTextureMatrix")
        imageAdjustmentsLocation = GLES20.glGetUniformLocation(program, "uImageAdjustments")
        bypassLocation = GLES20.glGetUniformLocation(program, "uBypass")
    }

    private fun compileShader(type: Int, source: String): Int {
        val shader = GLES20.glCreateShader(type)
        GLES20.glShaderSource(shader, source)
        GLES20.glCompileShader(shader)
        val compiled = IntArray(1)
        GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, compiled, 0)
        check(compiled[0] == GLES20.GL_TRUE) { "Could not compile EGL frame shader: ${GLES20.glGetShaderInfoLog(shader)}" }
        return shader
    }

    private fun floatBuffer(values: FloatArray): FloatBuffer =
        ByteBuffer.allocateDirect(values.size * Float.SIZE_BYTES)
            .order(ByteOrder.nativeOrder())
            .asFloatBuffer()
            .apply { put(values); position(0) }

    private data class Target(
        val surface: Surface,
        val eglSurface: EGLSurface,
        val width: Int,
        val height: Int,
        val presentationTimeEnabled: Boolean,
    )

    private data class TargetRequest(
        val surface: Surface,
        val width: Int,
        val height: Int,
    )

    private companion object {
        const val TAG = "FrameBridge"
        const val FPS_SAMPLE_INTERVAL_NS = 1_000_000_000L
        const val NANOS_PER_SECOND = 1_000_000_000.0
        const val NANOS_PER_MILLISECOND = 1_000_000.0
        const val MAX_TIMING_SAMPLES = 256
        const val MIN_CADENCE_INTERVAL_NS = 1_000_000L
        const val MAX_CADENCE_INTERVAL_NS = 2_000_000_000L
        const val DEFAULT_WIDTH = 640
        const val DEFAULT_HEIGHT = 360
        const val EGL_RECORDABLE_ANDROID = 0x3142
    }
}

data class TimingPercentiles(
    val sampleCount: Int,
    val p50Ms: Double? = null,
    val p95Ms: Double? = null,
    val p99Ms: Double? = null,
)

data class FrameTimingSnapshot(
    val textureUpdate: TimingPercentiles,
    val decoderCadenceVariation: TimingPercentiles,
    val encoderSubmit: TimingPercentiles,
    val previewSubmit: TimingPercentiles,
)
