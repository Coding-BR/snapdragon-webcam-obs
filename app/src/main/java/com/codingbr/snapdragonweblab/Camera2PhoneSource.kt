package com.codingbr.snapdragonweblab

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.Image
import android.media.ImageReader
import android.os.Handler
import android.os.Looper
import android.util.Range
import android.util.Size
import android.view.Surface
import android.view.TextureView
import android.view.WindowInsets
import java.util.ArrayDeque
import kotlin.math.abs
import kotlin.math.max

/** Camera2 source used now as a stand-in for the future USB UVC webcam source. */
class Camera2PhoneSource(
    context: Context,
    private val previewView: TextureView,
    private val cameraHandler: Handler,
    private val listener: FrameSourceListener,
) : FrameSource {
    private val appContext = context.applicationContext
    private val cameraManager = appContext.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val frameTimesNs = ArrayDeque<Long>()

    private var requested = false
    private var openingCamera = false
    private var lensFacing = CameraCharacteristics.LENS_FACING_BACK
    private var cameraId: String? = null
    private var characteristics: CameraCharacteristics? = null
    private var cameraDevice: CameraDevice? = null
    private var captureSession: CameraCaptureSession? = null
    private var previewSurface: Surface? = null
    private var imageReader: ImageReader? = null
    private var previewSize: Size? = null
    private var analysisSize: Size? = null
    private var frameCount = 0L

    override fun start(surfaceTexture: SurfaceTexture, viewWidth: Int, viewHeight: Int) {
        if (requested) {
            updatePreviewTransform(viewWidth, viewHeight)
            if (cameraDevice == null && !openingCamera && cameraId == null && viewWidth > 0 && viewHeight > 0) {
                openCamera(surfaceTexture, viewWidth, viewHeight)
            }
            return
        }
        requested = true
        if (viewWidth <= 0 || viewHeight <= 0) {
            publishState("Aguardando a área de prévia ficar disponível…")
            return
        }
        openCamera(surfaceTexture, viewWidth, viewHeight)
    }

    override fun stop() {
        requested = false
        closeCameraResources()
        publishState("Captura pausada; nenhum vídeo foi salvo.")
    }

    override fun switchLens() {
        lensFacing = if (lensFacing == CameraCharacteristics.LENS_FACING_BACK) {
            CameraCharacteristics.LENS_FACING_FRONT
        } else {
            CameraCharacteristics.LENS_FACING_BACK
        }
        val shouldRestart = requested
        closeCameraResources()
        resetMeasurements()
        val currentTexture = previewView.surfaceTexture
        if (shouldRestart && previewView.isAvailable && currentTexture != null) {
            requested = true
            openCamera(currentTexture, previewView.width, previewView.height)
        } else {
            publishState("Câmera alternada. Toque em Iniciar para abrir a prévia.")
        }
    }

    fun shutdown() {
        stop()
    }

    private fun openCamera(texture: SurfaceTexture, viewWidth: Int, viewHeight: Int) {
        if (!requested || cameraDevice != null) return
        if (appContext.checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requested = false
            publishState("Permissão da câmera necessária para iniciar.")
            return
        }

        try {
            val selectedId = cameraManager.cameraIdList.firstOrNull { id ->
                cameraManager.getCameraCharacteristics(id).get(CameraCharacteristics.LENS_FACING) == lensFacing
            } ?: cameraManager.cameraIdList.firstOrNull()
                ?: throw IllegalStateException("O Android não informou nenhuma câmera disponível.")

            cameraId = selectedId
            characteristics = cameraManager.getCameraCharacteristics(selectedId)
            val streamMap = characteristics?.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
                ?: throw IllegalStateException("A câmera não publicou os formatos de captura.")
            val surfaceSizes = streamMap.getOutputSizes(SurfaceTexture::class.java)?.toList().orEmpty()
            val yuvSizes = streamMap.getOutputSizes(ImageFormat.YUV_420_888)?.toList().orEmpty()
            previewSize = chooseSize(surfaceSizes, 1280, 720)
            analysisSize = chooseSize(yuvSizes, 640, 360)
            if (previewSize == null || analysisSize == null) {
                throw IllegalStateException("Não há combinação de prévia e análise YUV disponível.")
            }

            texture.setDefaultBufferSize(previewSize!!.width, previewSize!!.height)
            updatePreviewTransform(viewWidth, viewHeight)
            imageReader = ImageReader.newInstance(
                analysisSize!!.width,
                analysisSize!!.height,
                ImageFormat.YUV_420_888,
                2,
            ).also { reader ->
                reader.setOnImageAvailableListener(::onImageAvailable, cameraHandler)
            }

            publishState("Abrindo câmera ${if (lensFacing == CameraCharacteristics.LENS_FACING_FRONT) "frontal" else "traseira"}…")
            openingCamera = true
            cameraManager.openCamera(selectedId, cameraStateCallback, cameraHandler)
        } catch (error: SecurityException) {
            openingCamera = false
            requested = false
            publishState("O Android negou acesso à câmera: ${error.message ?: "sem detalhes"}")
        } catch (error: Exception) {
            openingCamera = false
            requested = false
            closeCameraResources()
            publishState("Falha ao abrir a câmera: ${error.message ?: error.javaClass.simpleName}")
        }
    }

    private val cameraStateCallback = object : CameraDevice.StateCallback() {
        override fun onOpened(camera: CameraDevice) {
            openingCamera = false
            if (!requested) {
                camera.close()
                return
            }
            cameraDevice = camera
            createPreviewSession(camera)
        }

        override fun onDisconnected(camera: CameraDevice) {
            openingCamera = false
            camera.close()
            if (cameraDevice === camera) cameraDevice = null
            captureSession = null
            publishState("A câmera foi desconectada.")
        }

        override fun onError(camera: CameraDevice, error: Int) {
            openingCamera = false
            camera.close()
            if (cameraDevice === camera) cameraDevice = null
            captureSession = null
            publishState("Erro da câmera Camera2 (código $error).")
        }
    }

    private fun createPreviewSession(camera: CameraDevice) {
        val texture = previewView.surfaceTexture ?: run {
            publishState("A superfície de prévia ainda não está pronta.")
            return
        }
        val size = previewSize ?: return
        val reader = imageReader ?: return
        try {
            texture.setDefaultBufferSize(size.width, size.height)
            previewSurface = Surface(texture)
            val surfaces = listOfNotNull(previewSurface, reader.surface)
            camera.createCaptureSession(surfaces, object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(session: CameraCaptureSession) {
                    if (!requested) {
                        session.close()
                        return
                    }
                    captureSession = session
                    try {
                        val request = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW).apply {
                            addTarget(previewSurface!!)
                            addTarget(reader.surface)
                            set(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
                            set(
                                CaptureRequest.CONTROL_AF_MODE,
                                CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_VIDEO,
                            )
                            preferredFpsRange()?.let {
                                set(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, it)
                            }
                        }.build()
                        session.setRepeatingRequest(request, null, cameraHandler)
                        publishState(
                            "Prévia local ativa • ${size.width}×${size.height} • análise YUV ${analysisSize?.width}×${analysisSize?.height}",
                        )
                    } catch (error: Exception) {
                        publishState("Não foi possível iniciar a prévia: ${error.message ?: "sem detalhes"}")
                    }
                }

                override fun onConfigureFailed(session: CameraCaptureSession) {
                    session.close()
                    publishState("O Android recusou esta combinação de prévia e análise.")
                }
            }, cameraHandler)
        } catch (error: Exception) {
            publishState("Falha ao configurar a prévia: ${error.message ?: error.javaClass.simpleName}")
        }
    }

    private fun preferredFpsRange(): Range<Int>? = characteristics
        ?.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)
        ?.filter { it.upper <= 30 && it.upper >= 24 }
        ?.maxByOrNull { it.upper }

    private fun onImageAvailable(reader: ImageReader) {
        val image = try {
            reader.acquireLatestImage()
        } catch (_: IllegalStateException) {
            null
        } ?: return

        try {
            frameCount += 1
            val timestamp = image.timestamp
            if (timestamp > 0L) {
                frameTimesNs.addLast(timestamp)
                val cutoff = timestamp - 2_000_000_000L
                while (frameTimesNs.size > 1 && frameTimesNs.first < cutoff) frameTimesNs.removeFirst()
            }
            val fps = measuredFps()
            val p95 = measuredP95IntervalMs()
            val metrics = FrameMetrics(
                width = image.width,
                height = image.height,
                fps = fps,
                p95IntervalMs = p95,
                meanLuma = estimateMeanLuma(image),
                frameCount = frameCount,
            )
            mainHandler.post {
                if (requested) listener.onFrameMetrics(metrics)
            }
        } finally {
            image.close()
        }
    }

    private fun measuredFps(): Double {
        if (frameTimesNs.size < 2) return 0.0
        val elapsed = frameTimesNs.last - frameTimesNs.first
        return if (elapsed > 0L) (frameTimesNs.size - 1) * 1_000_000_000.0 / elapsed else 0.0
    }

    private fun measuredP95IntervalMs(): Double {
        if (frameTimesNs.size < 3) return 0.0
        val times = frameTimesNs.toList()
        val intervals = times.zipWithNext { earlier, later -> (later - earlier).coerceAtLeast(0L) }.sorted()
        if (intervals.isEmpty()) return 0.0
        val index = ((intervals.size - 1) * 0.95).toInt()
        return intervals[index] / 1_000_000.0
    }

    private fun estimateMeanLuma(image: Image): Double {
        val plane = image.planes.firstOrNull() ?: return 0.0
        val buffer = plane.buffer.duplicate()
        val yStep = max(1, image.height / 12)
        val xStep = max(1, image.width / 16)
        var sum = 0L
        var samples = 0
        var y = 0
        while (y < image.height) {
            var x = 0
            while (x < image.width) {
                val index = y * plane.rowStride + x * plane.pixelStride
                if (index < buffer.limit()) {
                    sum += buffer.get(index).toInt() and 0xff
                    samples++
                }
                x += xStep
            }
            y += yStep
        }
        return if (samples > 0) sum.toDouble() / samples else 0.0
    }

    private fun chooseSize(sizes: List<Size>, targetWidth: Int, targetHeight: Int): Size? {
        if (sizes.isEmpty()) return null
        val targetRatio = targetWidth.toDouble() / targetHeight
        val bounded = sizes.filter { it.width <= 1920 && it.height <= 1080 }
        val candidates = bounded.ifEmpty { sizes }
        return candidates.minByOrNull { size ->
            val ratioPenalty = abs(size.width.toDouble() / size.height - targetRatio) * 10_000
            val areaPenalty = abs(size.width.toDouble() * size.height - targetWidth.toDouble() * targetHeight)
            ratioPenalty + areaPenalty
        }
    }

    private fun updatePreviewTransform(viewWidth: Int, viewHeight: Int) {
        val size = previewSize ?: return
        if (viewWidth <= 0 || viewHeight <= 0) return
        val rotation = previewView.display?.rotation ?: Surface.ROTATION_0
        val sensorOrientation = characteristics?.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 0
        val displayDegrees = when (rotation) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        val lensSign = if (lensFacing == CameraCharacteristics.LENS_FACING_FRONT) 1 else -1
        val relativeRotation = (sensorOrientation - displayDegrees * lensSign + 360) % 360
        val rotationRequired = relativeRotation % 180 != 0
        val scaleX = if (rotationRequired) {
            viewWidth.toFloat() / size.height
        } else {
            viewWidth.toFloat() / size.width
        }
        val scaleY = if (rotationRequired) {
            viewHeight.toFloat() / size.width
        } else {
            viewHeight.toFloat() / size.height
        }
        val finalScale = max(scaleX, scaleY)
        val matrix = Matrix()
        if (rotationRequired) {
            matrix.setScale(finalScale / scaleX, finalScale / scaleY, viewWidth / 2f, viewHeight / 2f)
        } else {
            matrix.setScale(
                viewHeight.toFloat() / viewWidth / scaleY * finalScale,
                viewWidth.toFloat() / viewHeight / scaleX * finalScale,
                viewWidth / 2f,
                viewHeight / 2f,
            )
        }
        // TextureView already compensates for sensor orientation; only correct device rotation here.
        matrix.postRotate(-displayDegrees.toFloat(), viewWidth / 2f, viewHeight / 2f)
        previewView.setTransform(matrix)
    }

    private fun closeCameraResources() {
        try { captureSession?.stopRepeating() } catch (_: Exception) { }
        try { captureSession?.abortCaptures() } catch (_: Exception) { }
        try { captureSession?.close() } catch (_: Exception) { }
        captureSession = null
        try { cameraDevice?.close() } catch (_: Exception) { }
        cameraDevice = null
        openingCamera = false
        try { imageReader?.close() } catch (_: Exception) { }
        imageReader = null
        try { previewSurface?.release() } catch (_: Exception) { }
        previewSurface = null
        previewSize = null
        analysisSize = null
        characteristics = null
        cameraId = null
    }

    private fun resetMeasurements() {
        frameTimesNs.clear()
        frameCount = 0L
    }

    private fun publishState(message: String) {
        mainHandler.post { listener.onSourceState(message) }
    }
}
