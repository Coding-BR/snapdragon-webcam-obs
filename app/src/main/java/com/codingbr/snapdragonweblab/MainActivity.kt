package com.codingbr.snapdragonweblab

import android.app.Activity
import android.content.pm.ApplicationInfo
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.text.InputType
import android.view.Gravity
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.AdapterView
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.Spinner
import android.widget.ScrollView
import android.widget.TextView
import android.util.Size
import androidx.media3.common.MediaItem
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Format
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.rtsp.RtspMediaSource
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.video.VideoFrameMetadataListener
import com.codingbr.snapdragonweblab.diagnostics.RuntimeDiagnosticsSampler
import com.codingbr.snapdragonweblab.transport.discovery.DiscoveredPc
import com.codingbr.snapdragonweblab.transport.discovery.PcDiscoveryReceiver
import com.codingbr.snapdragonweblab.transport.video.EglFrameBridge
import com.codingbr.snapdragonweblab.transport.video.LowLatencyMediaCodecRenderersFactory
import com.codingbr.snapdragonweblab.transport.video.FrameTimingSnapshot
import com.codingbr.snapdragonweblab.transport.video.StreamPackSurfaceSource
import com.codingbr.snapdragonweblab.transport.video.TimingPercentiles
import com.codingbr.snapdragonweblab.transport.video.ImageAdjustments
import com.codingbr.snapdragonweblab.transport.video.ImageProfile
import com.codingbr.snapdragonweblab.transport.SrtDataSource
import com.codingbr.snapdragonweblab.transport.SrtRttVariationTracker
import com.codingbr.snapdragonweblab.transport.toSrtSendMetrics
import io.github.thibaultbee.srtdroid.core.enums.SockOpt
import io.github.thibaultbee.srtdroid.core.enums.Transtype
import io.github.thibaultbee.srtdroid.core.models.SrtSocket
import io.github.thibaultbee.streampack.core.streamers.single.VideoOnlySingleStreamer
import io.github.thibaultbee.streampack.core.streamers.single.VideoConfig
import io.github.thibaultbee.streampack.core.elements.metrics.WithEndpointMetrics
import io.github.thibaultbee.streampack.ext.srt.configuration.mediadescriptor.SrtMediaDescriptor
import io.github.thibaultbee.streampack.ext.srt.elements.endpoints.SrtRawMetrics
import io.github.thibaultbee.streampack.core.elements.utils.extensions.isNaturalToPortrait
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.flow.collect
import kotlin.math.roundToInt
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Caps live SRT buffering below Media3's built-in 500 ms minimum for the default policy. */
private class LowLatencyStreamingLoadControl : DefaultLoadControl() {
    @Volatile
    var lastObservedBufferUs: Long = 0L
        private set

    @Volatile
    var lastLoadingDecision: Boolean = false
        private set

    override fun shouldContinueLoading(parameters: LoadControl.Parameters): Boolean {
        lastObservedBufferUs = parameters.bufferedDurationUs
        lastLoadingDecision = parameters.bufferedDurationUs < MAX_BUFFERED_DURATION_US &&
            super.shouldContinueLoading(parameters)
        return lastLoadingDecision
    }

    override fun shouldStartPlayback(parameters: LoadControl.Parameters): Boolean {
        val configuredBufferUs = if (parameters.rebuffering) REBUFFER_BUFFER_US else START_BUFFER_US
        val minBufferUs = if (parameters.targetLiveOffsetUs != C.TIME_UNSET) {
            minOf(configuredBufferUs, parameters.targetLiveOffsetUs / 2)
        } else {
            configuredBufferUs
        }
        val playoutBufferUs = (parameters.bufferedDurationUs / parameters.playbackSpeed).toLong()
        return minBufferUs <= 0L || playoutBufferUs >= minBufferUs
    }

    private companion object {
        const val MAX_BUFFERED_DURATION_US = 120_000L
        const val START_BUFFER_US = 50_000L
        const val REBUFFER_BUFFER_US = 100_000L
    }
}

class MainActivity : Activity() {
    private lateinit var previewSurface: SurfaceView
    private lateinit var endpointField: EditText
    private lateinit var outputEndpointField: EditText
    private lateinit var status: TextView
    private lateinit var metrics: TextView
    private lateinit var outputStatus: TextView
    private lateinit var imageProfileSpinner: Spinner
    private lateinit var imageProfileStatus: TextView
    private lateinit var brightnessSeekBar: SeekBar
    private lateinit var contrastSeekBar: SeekBar
    private lateinit var saturationSeekBar: SeekBar
    private lateinit var gammaSeekBar: SeekBar
    private lateinit var discoveryStatus: TextView
    private lateinit var discoveryResults: LinearLayout
    private lateinit var pcDiscoveryReceiver: PcDiscoveryReceiver
    private var currentImageProfile = ImageProfile.ORIGINAL
    private var currentImageAdjustments = ImageAdjustments.ORIGINAL
    private var updatingImageControls = false
    private var player: ExoPlayer? = null
    private var playerFrameMetadataCounter = 0L
    @Volatile private var playerSpeedForDiagnostics = 1.0f
    @Volatile private var playerBufferedDurationMs = 0L
    @Volatile private var playerBufferSampleElapsedRealtimeMs = 0L
    private val lowLatencyLoadControl = LowLatencyStreamingLoadControl()
    private lateinit var frameBridge: EglFrameBridge
    private var outputStreamer: VideoOnlySingleStreamer? = null
    private val outputScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val outputMonitorJobs = mutableListOf<Job>()
    private var outputIsOpen = false
    private var outputIsStreaming = false
    private var outputFailure: String? = null
    private var outputFramesSubmitted = 0L
    private var inputFramesDecoded = 0L
    private var previewFramesSubmitted = 0L
    private var nonMonotonicTimestampDrops = 0L
    private var videoWidth = 0
    private var videoHeight = 0
    private var inputFps = 0.0
    private var inputNominalFrameRate: Int? = null
    private var outputConfiguredFrameRate = 0
    private var renderTimingSummary: String? = null
    private var runtimeDiagnosticsSummary = "Recursos do telefone: aguardando sessão"
    private var inputSrtMetricsSummary = "Entrada SRT: aguardando conexão"
    private var outputSrtMetricsSummary = "Saída SRT: aguardando conexão"
    private lateinit var runtimeDiagnosticsSampler: RuntimeDiagnosticsSampler
    private var debugConnectEndpoint: String? = null
    private var debugOutputEndpoint: String? = null
    private var debugOutputAutoStarted = false
    private val reconnectHandler = Handler(Looper.getMainLooper())
    private var inputReconnectRunnable: Runnable? = null
    private var inputConnectionRequested = false
    private var inputReconnectAttempts = 0
    private var activeInputEndpoint: String? = null
    private var outputConnectionRequested = false
    private var outputReconnectAttempts = 0
    private var outputReconnectRunnable: Runnable? = null
    private var outputStartInProgress = false
    private var outputWaitingForInput = false
    private var outputGeneration = 0L
    private var activeOutputEndpoint: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        runtimeDiagnosticsSampler = RuntimeDiagnosticsSampler(applicationContext) { snapshot ->
            runOnUiThread {
                if (inputConnectionRequested) {
                    runtimeDiagnosticsSummary = snapshot.displayText()
                    recordDebugSrtEvent(snapshot.diagnosticLine())
                    player?.let { activePlayer ->
                        playerBufferedDurationMs = activePlayer.totalBufferedDuration
                        adjustLiveCatchUpSpeed(activePlayer)
                        playerBufferedDurationMs = activePlayer.totalBufferedDuration
                        playerBufferSampleElapsedRealtimeMs = SystemClock.elapsedRealtime()
                        recordDebugSrtEvent(
                            "player_buffered_duration_ms=$playerBufferedDurationMs " +
                                "player_speed=${activePlayer.playbackParameters.speed} " +
                                "load_control_buffered_ms=${lowLatencyLoadControl.lastObservedBufferUs / 1_000} " +
                                "load_control_continue=${lowLatencyLoadControl.lastLoadingDecision} " +
                                "state=${activePlayer.playbackState} " +
                                "live=${activePlayer.isCurrentMediaItemLive} " +
                                "dynamic=${activePlayer.isCurrentMediaItemDynamic} " +
                                "live_offset_ms=${activePlayer.currentLiveOffset} " +
                                "position_ms=${activePlayer.currentPosition} buffered_position_ms=${activePlayer.bufferedPosition}"
                        )
                    }
                    updateInputMetrics()
                }
            }
        }
        if (Build.VERSION.SDK_INT < 35) {
            window.statusBarColor = BACKGROUND
            window.navigationBarColor = BACKGROUND
        }
        frameBridge = EglFrameBridge(
            onError = { error ->
                recordDebugSrtEvent("egl_error type=${error.javaClass.simpleName} detail=${safeDiagnostic(error.message)}")
                runOnUiThread {
                    if (this::outputStatus.isInitialized) outputStatus.text = "Compositor EGL: ${error.message}"
                }
            },
            onDecodedFrame = { count, timestampNs, width, height ->
                recordDebugSrtEvent("decoded_frame_available count=$count timestamp_ns=$timestampNs size=${width}x$height")
                runOnUiThread {
                    inputFramesDecoded = count
                    updateInputMetrics()
                }
            },
            onDecodedFps = { fps, elapsedRealtimeNs ->
                val fpsText = String.format(Locale.US, "%.1f", fps)
                recordDebugSrtEvent("decoded_fps=$fpsText elapsed_realtime_ns=$elapsedRealtimeNs")
                runOnUiThread {
                    inputFps = fps
                    updateInputMetrics()
                    maybeStartDebugOutput()
                    maybeResumeOutput()
                }
            },
            onEncoderFrameSubmitted = { count, timestampNs, width, height ->
                recordDebugSrtEvent("encoder_surface_frame_submitted count=$count timestamp_ns=$timestampNs size=${width}x$height")
                runOnUiThread {
                    outputFramesSubmitted = count
                    outputStreamer?.let(::refreshOutputStatus)
                }
            },
            onPreviewFrameSubmitted = { count, timestampNs, width, height ->
                recordDebugSrtEvent("preview_surface_frame_submitted count=$count timestamp_ns=$timestampNs size=${width}x$height")
                runOnUiThread {
                    previewFramesSubmitted = count
                    updateInputMetrics()
                }
            },
            onNonMonotonicFrameTimestamp = { count, timestampNs, previousTimestampNs, width, height ->
                recordDebugSrtEvent(
                    "non_monotonic_decoder_pts count=$count timestamp_ns=$timestampNs previous_timestamp_ns=$previousTimestampNs size=${width}x$height encoder_frame_skipped=true"
                )
                runOnUiThread {
                    nonMonotonicTimestampDrops = count
                    updateInputMetrics()
                }
            },
            onFrameTimingSnapshot = { snapshot, elapsedRealtimeNs ->
                val summary = formatFrameTiming(snapshot)
                val details = listOf(
                    timingDiagnostic("texture_update", snapshot.textureUpdate),
                    timingDiagnostic("decoder_cadence_variation", snapshot.decoderCadenceVariation),
                    timingDiagnostic("encoder_submit", snapshot.encoderSubmit),
                    timingDiagnostic("preview_submit", snapshot.previewSubmit),
                ).joinToString(" ")
                recordDebugSrtEvent("frame_timing elapsed_realtime_ns=$elapsedRealtimeNs $details")
                runOnUiThread {
                    renderTimingSummary = summary
                    updateInputMetrics()
                }
            },
        )
        player = ExoPlayer.Builder(this)
            .setLoadControl(lowLatencyLoadControl)
            .setRenderersFactory(LowLatencyMediaCodecRenderersFactory(this, ::recordDebugSrtEvent))
            .build().also { exoPlayer ->
            exoPlayer.volume = 0f
            exoPlayer.setVideoFrameMetadataListener(
                VideoFrameMetadataListener { presentationTimeUs, releaseTimeNs, format, _ ->
                    if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
                        playerFrameMetadataCounter += 1L
                        if (playerFrameMetadataCounter % PLAYER_FRAME_METADATA_SAMPLE_INTERVAL == 0L) {
                            val bufferedDurationMs = playerBufferedDurationMs
                            val bufferSampleElapsedRealtimeMs = playerBufferSampleElapsedRealtimeMs
                            val callbackElapsedRealtimeNs = SystemClock.elapsedRealtimeNanos()
                            val callbackNanoTimeNs = System.nanoTime()
                            val bufferSampleAgeMs = if (bufferSampleElapsedRealtimeMs > 0L) {
                                callbackElapsedRealtimeNs / 1_000_000L - bufferSampleElapsedRealtimeMs
                            } else {
                                -1L
                            }
                            recordDebugSrtEvent(
                                "player_video_frame_metadata sample_index=$playerFrameMetadataCounter " +
                                    "presentation_time_us=$presentationTimeUs release_time_ns=$releaseTimeNs " +
                                    "callback_elapsed_realtime_ns=$callbackElapsedRealtimeNs " +
                                    "callback_nano_time_ns=$callbackNanoTimeNs " +
                                    "speed=$playerSpeedForDiagnostics " +
                                    "player_buffered_duration_ms=$bufferedDurationMs " +
                                    "player_buffer_sample_age_ms=$bufferSampleAgeMs " +
                                    "load_control_buffered_ms=${lowLatencyLoadControl.lastObservedBufferUs / 1_000} " +
                                    "load_control_continue=${lowLatencyLoadControl.lastLoadingDecision} " +
                                    "width=${format.width} height=${format.height}"
                            )
                        }
                    }
                }
            )
            exoPlayer.addListener(object : Player.Listener {
                override fun onPlaybackStateChanged(playbackState: Int) {
                    recordDebugSrtEvent("player_state value=$playbackState is_playing=${exoPlayer.isPlaying}")
                    status.text = when (playbackState) {
                        Player.STATE_BUFFERING -> "Abrindo ou aguardando o fluxo de vídeo…"
                        Player.STATE_READY -> if (exoPlayer.isPlaying) "Recebendo vídeo do PC" else "Conectado; aguardando reprodução"
                        Player.STATE_ENDED -> if (inputConnectionRequested) {
                            "Fluxo do PC encerrado · preparando reconexão"
                        } else {
                            "O fluxo do PC foi encerrado"
                        }
                        else -> "Desconectado"
                    }
                    if (playbackState == Player.STATE_ENDED && inputConnectionRequested) {
                        videoWidth = 0
                        videoHeight = 0
                        inputFps = 0.0
                        inputNominalFrameRate = null
                        renderTimingSummary = null
                        frameBridge.resetFpsWindow()
                        updateInputMetrics()
                        scheduleInputReconnect("stream_ended")
                    }
                }

                override fun onIsPlayingChanged(isPlaying: Boolean) {
                    recordDebugSrtEvent("player_is_playing value=$isPlaying")
                    if (isPlaying) {
                        inputReconnectAttempts = 0
                        cancelInputReconnect()
                        status.text = "Recebendo vídeo do PC"
                        maybeStartDebugOutput()
                        maybeResumeOutput()
                    }
                }

                override fun onVideoSizeChanged(videoSize: VideoSize) {
                    if (videoSize.width > 0 && videoSize.height > 0) {
                        videoWidth = videoSize.width
                        videoHeight = videoSize.height
                        frameBridge.configure(videoSize.width, videoSize.height)
                        recordDebugSrtEvent("input_video_size=${videoSize.width}x${videoSize.height}")
                        Log.i(TAG, "input_video_size=${videoSize.width}x${videoSize.height}")
                        updateInputMetrics()
                        maybeStartDebugOutput()
                        maybeResumeOutput()
                    }
                }

                override fun onPlayerError(error: PlaybackException) {
                    recordDebugSrtEvent(
                        "player_error code=${error.errorCodeName} detail=${safeDiagnostic(error.message)} " +
                            "cause_chain=${diagnosticCauseChain(error)}"
                    )
                    Log.e(TAG, "input_playback_error=${error.errorCodeName}", error)
                    if (inputConnectionRequested) {
                        videoWidth = 0
                        videoHeight = 0
                        inputFps = 0.0
                        inputNominalFrameRate = null
                        renderTimingSummary = null
                        frameBridge.resetFpsWindow()
                        updateInputMetrics()
                        status.text = "Falha ao receber SRT: ${error.errorCodeName}"
                        metrics.text = error.message ?: "Verifique o endereço do PC e a rede local."
                        scheduleInputReconnect("player_error_${error.errorCodeName}")
                    }
                }
            })
            exoPlayer.addAnalyticsListener(object : AnalyticsListener {
                override fun onVideoInputFormatChanged(
                    eventTime: AnalyticsListener.EventTime,
                    format: Format,
                    decoderReuseEvaluation: DecoderReuseEvaluation?,
                ) {
                    val reportedFrameRate = format.frameRate
                    val previousFrameRate = inputNominalFrameRate
                    val selectedOutputFrameRate = reportedFrameRate
                        .takeIf { it.isFinite() && it > 0f }
                        ?.roundToInt()
                        ?.coerceIn(1, MAX_OUTPUT_FRAME_RATE)
                    inputNominalFrameRate = selectedOutputFrameRate
                    if (selectedOutputFrameRate != null && outputConfiguredFrameRate > 0 &&
                        selectedOutputFrameRate != outputConfiguredFrameRate
                    ) {
                        recordDebugSrtEvent(
                            "input_video_frame_rate_changed previous_output_fps=$outputConfiguredFrameRate " +
                                "new_source_fps=$selectedOutputFrameRate output_reconfiguration_required=true"
                        )
                        if (outputConnectionRequested) scheduleOutputReconnect("input_frame_rate_changed")
                    }
                    if (previousFrameRate != selectedOutputFrameRate && outputConfiguredFrameRate == 0) {
                        recordDebugSrtEvent("input_video_frame_rate_available fps=${selectedOutputFrameRate ?: "unknown"}")
                    }
                    recordDebugSrtEvent(
                        "input_video_format size=${format.width}x${format.height} " +
                            "source_fps=$reportedFrameRate output_fps=${selectedOutputFrameRate ?: DEFAULT_OUTPUT_FRAME_RATE}"
                    )
                    updateInputMetrics()
                    maybeStartDebugOutput()
                    maybeResumeOutput()
                }
            })
        }
        setContentView(buildScreen())
        pcDiscoveryReceiver = PcDiscoveryReceiver(
            context = applicationContext,
            onDevicesChanged = ::updateDiscoveredPcs,
            onFailure = { detail ->
                if (this::discoveryStatus.isInitialized) {
                    discoveryStatus.text = "Busca local indisponível · $detail"
                }
            },
        )
        val debugSrtLoopback = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 &&
            intent.action == ACTION_DEBUG_SRT_LOOPBACK
        debugConnectEndpoint = if (
            applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 &&
            intent.action == ACTION_DEBUG_CONNECT
        ) intent.getStringExtra(EXTRA_DEBUG_INPUT_ENDPOINT) else null
        debugConnectEndpoint?.let { endpointField.setText(it) }
        debugOutputEndpoint = if (
            applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 &&
            intent.action == ACTION_DEBUG_CONNECT
        ) intent.getStringExtra(EXTRA_DEBUG_OUTPUT_ENDPOINT) else null
        debugOutputEndpoint?.let { outputEndpointField.setText(it) }
        frameBridge.initialize { decoderSurface ->
            runOnUiThread {
                player?.setVideoSurface(decoderSurface)
                if (debugConnectEndpoint != null) {
                    Log.i(TAG, "debug_input_connect_requested")
                    connect()
                } else {
                    status.text = "Pronto para receber o vídeo do PC"
                }
            }
        }
        if (debugSrtLoopback) runSrtLoopbackProbe()
    }

    override fun onStart() {
        super.onStart()
        if (this::pcDiscoveryReceiver.isInitialized) pcDiscoveryReceiver.start()
    }

    override fun onStop() {
        if (this::pcDiscoveryReceiver.isInitialized) pcDiscoveryReceiver.stop()
        super.onStop()
    }

    override fun onDestroy() {
        if (this::pcDiscoveryReceiver.isInitialized) pcDiscoveryReceiver.close()
        inputConnectionRequested = false
        runtimeDiagnosticsSampler.close()
        cancelInputReconnect()
        outputConnectionRequested = false
        syncKeepScreenOn()
        outputGeneration++
        cancelOutputReconnect()
        val activeStreamer = outputStreamer
        outputStreamer = null
        clearOutputMonitors()
        player?.release()
        player = null
        outputScope.launch {
            try {
                if (activeStreamer != null) {
                    runCatching { activeStreamer.stopStream() }
                    activeStreamer.release()
                }
            } finally {
                frameBridge.release()
                outputScope.cancel()
            }
        }
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) return
        recordDebugSrtEvent("debug_intent_received action=${intent.action ?: "none"}")

        when (intent.action) {
            ACTION_DEBUG_CONNECT -> {
                disconnect()
                debugConnectEndpoint = intent.getStringExtra(EXTRA_DEBUG_INPUT_ENDPOINT)
                debugOutputEndpoint = intent.getStringExtra(EXTRA_DEBUG_OUTPUT_ENDPOINT)
                debugOutputAutoStarted = false
                endpointField.setText(debugConnectEndpoint.orEmpty())
                outputEndpointField.setText(debugOutputEndpoint.orEmpty())

                if (debugConnectEndpoint.isNullOrBlank()) {
                    status.text = "O comando de depuração não informou o endereço de entrada"
                } else if (frameBridge.decoderSurface != null) {
                    connect()
                }
            }

            ACTION_DEBUG_SRT_LOOPBACK -> runSrtLoopbackProbe()
        }
    }

    private fun buildScreen(): View {
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(24))
            setBackgroundColor(BACKGROUND)
        }
        content.setOnApplyWindowInsetsListener { view, insets ->
            val left: Int
            val top: Int
            val right: Int
            val bottom: Int
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                left = safe.left
                top = safe.top
                right = safe.right
                bottom = safe.bottom
            } else {
                @Suppress("DEPRECATION")
                left = insets.systemWindowInsetLeft
                @Suppress("DEPRECATION")
                top = insets.systemWindowInsetTop
                @Suppress("DEPRECATION")
                right = insets.systemWindowInsetRight
                @Suppress("DEPRECATION")
                bottom = insets.systemWindowInsetBottom
            }
            view.setPadding(dp(20) + left, dp(18) + top, dp(20) + right, dp(24) + bottom)
            insets
        }
        content.post { content.requestApplyInsets() }

        content.addView(label("SNAPDRAGON WEBCAM LAB", 13f, MUTED, bold = true), matchWrap())
        content.addView(label("Processador remoto REDMAGIC", 24f, Color.WHITE, bold = true).apply {
            setPadding(0, dp(8), 0, dp(14))
        }, matchWrap())

        val connectionCard = card()
        connectionCard.addView(label("TRANSPORTE PC ↔ TELEFONE", 11f, MUTED, bold = true), matchWrap())
        connectionCard.addView(label(
            "SRT é o padrão. RTSP/H.264 é experimental para comparação; a webcam permanece conectada somente ao PC.",
            12f,
            MUTED,
        ), matchWrap().apply { topMargin = dp(6) })
        endpointField = EditText(this).apply {
            hint = "srt://IP_PRIVADO_DO_PC:9998?mode=caller ou rtsp://IP_PRIVADO_DO_PC:8554/stream"
            setSingleLine(true)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            setTextColor(Color.WHITE)
            setHintTextColor(MUTED)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(0xFF0A1721.toInt())
                cornerRadius = dp(9).toFloat()
                setStroke(dp(1), 0xFF31515D.toInt())
            }
        }
        connectionCard.addView(endpointField, matchWrap().apply { topMargin = dp(10) })
        connectionCard.addView(label(
            "O agente do PC abre o listener SRT; o telefone conecta como caller usando o IP privado do PC. A webcam permanece ligada somente ao PC.",
            12f,
            MUTED,
        ), matchWrap().apply { topMargin = dp(8) })

        status = label("Desconectado", 14f, Color.WHITE, bold = true).apply {
            setPadding(0, dp(12), 0, dp(8))
        }
        connectionCard.addView(status, matchWrap())
        discoveryStatus = label("Buscando agente do PC na rede local…", 12f, MUTED).apply {
            setPadding(0, dp(4), 0, dp(4))
        }
        connectionCard.addView(discoveryStatus, matchWrap())
        discoveryResults = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        connectionCard.addView(discoveryResults, matchWrap())

        val buttons = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        buttons.addView(button("Conectar") { connect() }, LinearLayout.LayoutParams(0, dp(48), 1f))
        buttons.addView(button("Parar") { disconnect() }, LinearLayout.LayoutParams(0, dp(48), 1f).apply {
            marginStart = dp(8)
        })
        connectionCard.addView(buttons, matchWrap().apply { topMargin = dp(4) })
        content.addView(connectionCard, matchWrap().apply { bottomMargin = dp(12) })

        val outputCard = card()
        outputCard.addView(label("RETORNO DE VÍDEO PARA O OBS", 11f, MUTED, bold = true), matchWrap())
        outputCard.addView(label(
            "No PC, configure uma fonte Media Source SRT em modo listener na porta 9999; a entrada do vídeo usa a porta 9998.",
            12f,
            MUTED,
        ), matchWrap().apply { topMargin = dp(6) })
        outputEndpointField = EditText(this).apply {
            hint = "srt://IP_LOCAL:9999?mode=caller&latency=30000&payload_size=1316&transtype=live&messageapi=1"
            setSingleLine(true)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            setTextColor(Color.WHITE)
            setHintTextColor(MUTED)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(0xFF0A1721.toInt())
                cornerRadius = dp(9).toFloat()
                setStroke(dp(1), 0xFF31515D.toInt())
            }
        }
        outputCard.addView(outputEndpointField, matchWrap().apply { topMargin = dp(10) })
        outputStatus = label("Parado · conecte primeiro a entrada SRT do PC", 13f, Color.WHITE).apply {
            setPadding(0, dp(10), 0, dp(8))
        }
        outputCard.addView(outputStatus, matchWrap())
        val outputButtons = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        outputButtons.addView(button("Iniciar retorno") { startOutput() }, LinearLayout.LayoutParams(0, dp(48), 1f))
        outputButtons.addView(button("Parar retorno") { stopOutput() }, LinearLayout.LayoutParams(0, dp(48), 1f).apply {
            marginStart = dp(8)
        })
        outputCard.addView(outputButtons, matchWrap().apply { topMargin = dp(4) })
        outputCard.addView(label(
            "No OBS do PC, crie uma fonte Media Source com formato MPEG-TS e SRT em modo listener na porta escolhida. O telefone publica como caller. O retorno atual é vídeo; o áudio continua no PC.",
            12f,
            MUTED,
        ), matchWrap().apply { topMargin = dp(8) })
        content.addView(outputCard, matchWrap().apply { bottomMargin = dp(12) })

        previewSurface = SurfaceView(this).apply {
            setBackgroundColor(Color.BLACK)
            holder.addCallback(object : SurfaceHolder.Callback {
                override fun surfaceCreated(holder: SurfaceHolder) {
                    frameBridge.setPreviewSurface(holder.surface, width, height)
                }

                override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
                    frameBridge.setPreviewSurface(holder.surface, width, height)
                }

                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    frameBridge.setPreviewSurface(null)
                }
            })
        }
        content.addView(previewSurface, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            dp(220),
        ).apply { bottomMargin = dp(12) })

        content.addView(buildImageProcessingCard(), matchWrap().apply { bottomMargin = dp(12) })

        val metricsCard = card()
        metricsCard.addView(label("DIAGNÓSTICO", 11f, MUTED, bold = true), matchWrap())
        metrics = label("Resolução: aguardando primeiro quadro\nFPS decodificados: --\nTempos EGL: aguardando quadros\nLatência ponta a ponta/perdas de rede: não medidas", 13f, Color.WHITE).apply {
            setPadding(0, dp(10), 0, 0)
        }
        metricsCard.addView(metrics, matchWrap())
        content.addView(metricsCard, matchWrap().apply { bottomMargin = dp(12) })

        content.addView(label(
            "A webcam conecta somente ao PC. O telefone recebe vídeo pela rede local e aplica o perfil EGL escolhido à prévia e ao retorno; a câmera interna não participa do fluxo. Áudio, latência, reconexão e validação visual no OBS ainda precisam de ensaio.",
            12f,
            MUTED,
        ), matchWrap())

        return ScrollView(this).apply {
            isFillViewport = true
            addView(content, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
    }

    private fun updateDiscoveredPcs(devices: List<DiscoveredPc>) {
        if (!this::discoveryStatus.isInitialized || !this::discoveryResults.isInitialized) return
        discoveryResults.removeAllViews()
        if (devices.isEmpty()) {
            discoveryStatus.text = "Nenhum agente detectado · mantenha o agente PC ativo na mesma rede Wi‑Fi"
            return
        }

        discoveryStatus.text = "${devices.size} agente(s) PC detectado(s) · conexão manual"
        if (devices.size == 1 && endpointField.text.isNullOrBlank()) {
            endpointField.setText(devices.single().inputEndpoint())
            if (outputEndpointField.text.isNullOrBlank()) {
                outputEndpointField.setText(devices.single().outputEndpoint())
            }
        }
        devices.forEach { device ->
            discoveryResults.addView(button(
                "Usar PC ${device.address}:${device.srtPort} · ${device.width}×${device.height}@${device.fps}",
            ) {
                endpointField.setText(device.inputEndpoint())
                if (outputEndpointField.text.isNullOrBlank()) {
                    outputEndpointField.setText(device.outputEndpoint())
                }
                discoveryStatus.text = "Endereços preenchidos · toque Conectar para iniciar a sessão"
            }, matchWrap().apply { topMargin = dp(4) })
        }
    }

    private fun DiscoveredPc.inputEndpoint() =
        "srt://$address:$srtPort?mode=caller&latency=${latencyMs * 1_000}&payload_size=1316&transtype=live&messageapi=1"

    private fun DiscoveredPc.outputEndpoint() =
        "srt://$address:9999?mode=caller&latency=30000&payload_size=1316&transtype=live&messageapi=1"

    private fun buildImageProcessingCard(): View {
        val processingCard = card()
        processingCard.addView(label("PROCESSAMENTO DE IMAGEM NO REDMAGIC", 11f, MUTED, bold = true), matchWrap())
        processingCard.addView(label(
            "O perfil é aplicado no shader EGL à prévia e ao vídeo enviado ao PC. A troca mantém a sessão ativa.",
            12f,
            MUTED,
        ), matchWrap().apply { topMargin = dp(6) })

        imageProfileSpinner = Spinner(this)
        imageProfileSpinner.adapter = ArrayAdapter(
            this,
            android.R.layout.simple_spinner_item,
            ImageProfile.entries.map(ImageProfile::displayName),
        ).also { it.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item) }
        imageProfileSpinner.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, id: Long) {
                val profile = ImageProfile.entries.getOrNull(position) ?: return
                if (profile == ImageProfile.MANUAL) {
                    applyManualImageAdjustments()
                } else {
                    applyImageProfile(profile)
                }
            }

            override fun onNothingSelected(parent: AdapterView<*>?) = Unit
        }
        processingCard.addView(imageProfileSpinner, matchWrap().apply { topMargin = dp(8) })
        imageProfileStatus = label("Perfil Original · filtros desativados", 12f, Color.WHITE).apply {
            setPadding(0, dp(4), 0, dp(4))
        }
        processingCard.addView(imageProfileStatus, matchWrap())

        brightnessSeekBar = addImageAdjustmentControl(
            processingCard,
            title = "Brilho",
            max = BRIGHTNESS_MAX_PROGRESS,
            initial = BRIGHTNESS_DEFAULT_PROGRESS,
            formatValue = { progress ->
                String.format(Locale.US, "%+.0f%%", (progress - BRIGHTNESS_DEFAULT_PROGRESS) * 0.5f)
            },
        ) { onImageControlChanged() }
        contrastSeekBar = addImageAdjustmentControl(
            processingCard,
            title = "Contraste",
            max = CONTRAST_MAX_PROGRESS,
            initial = CONTRAST_DEFAULT_PROGRESS,
            formatValue = { progress -> String.format(Locale.US, "%.2f×", 0.5f + progress / 100f) },
        ) { onImageControlChanged() }
        saturationSeekBar = addImageAdjustmentControl(
            processingCard,
            title = "Saturação",
            max = SATURATION_MAX_PROGRESS,
            initial = SATURATION_DEFAULT_PROGRESS,
            formatValue = { progress -> String.format(Locale.US, "%.2f×", progress / 100f) },
        ) { onImageControlChanged() }
        gammaSeekBar = addImageAdjustmentControl(
            processingCard,
            title = "Gamma",
            max = GAMMA_MAX_PROGRESS,
            initial = GAMMA_DEFAULT_PROGRESS,
            formatValue = { progress -> String.format(Locale.US, "%.2f", 0.5f + progress / 100f) },
        ) { onImageControlChanged() }
        return processingCard
    }

    private fun addImageAdjustmentControl(
        parent: LinearLayout,
        title: String,
        max: Int,
        initial: Int,
        formatValue: (Int) -> String,
        onChanged: () -> Unit,
    ): SeekBar {
        val control = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(4), 0, 0)
        }
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        row.addView(label(title, 12f, MUTED), LinearLayout.LayoutParams(0, dp(24), 1f))
        val value = label(formatValue(initial), 12f, Color.WHITE).apply { gravity = Gravity.END }
        row.addView(value, LinearLayout.LayoutParams(dp(64), dp(24)))
        control.addView(row, matchWrap())

        val seekBar = SeekBar(this).apply {
            this.max = max
            progress = initial
            progressTintList = android.content.res.ColorStateList.valueOf(ACCENT)
            thumbTintList = android.content.res.ColorStateList.valueOf(ACCENT)
        }
        seekBar.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(seekBar: SeekBar?, progress: Int, fromUser: Boolean) {
                value.text = formatValue(progress)
                if (fromUser && !updatingImageControls) onChanged()
            }

            override fun onStartTrackingTouch(seekBar: SeekBar?) = Unit
            override fun onStopTrackingTouch(seekBar: SeekBar?) = Unit
        })
        control.addView(seekBar, matchWrap())
        parent.addView(control, matchWrap())
        return seekBar
    }

    private fun applyImageProfile(profile: ImageProfile) {
        currentImageProfile = profile
        currentImageAdjustments = profile.adjustments
        updatingImageControls = true
        brightnessSeekBar.progress = brightnessToProgress(profile.adjustments.brightness)
        contrastSeekBar.progress = contrastToProgress(profile.adjustments.contrast)
        saturationSeekBar.progress = saturationToProgress(profile.adjustments.saturation)
        gammaSeekBar.progress = gammaToProgress(profile.adjustments.gamma)
        updatingImageControls = false
        applyCurrentImageAdjustments()
    }

    private fun applyManualImageAdjustments() {
        currentImageProfile = ImageProfile.MANUAL
        currentImageAdjustments = ImageAdjustments(
            brightness = (brightnessSeekBar.progress - BRIGHTNESS_DEFAULT_PROGRESS) / 200f,
            contrast = 0.5f + contrastSeekBar.progress / 100f,
            saturation = saturationSeekBar.progress / 100f,
            gamma = 0.5f + gammaSeekBar.progress / 100f,
            bypass = false,
        )
        applyCurrentImageAdjustments()
    }

    private fun onImageControlChanged() {
        if (imageProfileSpinner.selectedItemPosition != ImageProfile.MANUAL.ordinal) {
            imageProfileSpinner.setSelection(ImageProfile.MANUAL.ordinal)
        }
        applyManualImageAdjustments()
    }

    private fun applyCurrentImageAdjustments() {
        frameBridge.setImageAdjustments(currentImageAdjustments)
        val profileName = currentImageProfile.displayName
        imageProfileStatus.text = "$profileName · brilho ${String.format(Locale.US, "%+.2f", currentImageAdjustments.brightness)} · " +
            "contraste ${String.format(Locale.US, "%.2f", currentImageAdjustments.contrast)}× · " +
            "saturação ${String.format(Locale.US, "%.2f", currentImageAdjustments.saturation)}× · " +
            "gamma ${String.format(Locale.US, "%.2f", currentImageAdjustments.gamma)}"
        recordDebugSrtEvent(
            "image_profile name=${currentImageProfile.name.lowercase(Locale.US)} " +
                "brightness=${currentImageAdjustments.brightness} contrast=${currentImageAdjustments.contrast} " +
                "saturation=${currentImageAdjustments.saturation} gamma=${currentImageAdjustments.gamma} " +
                "bypass=${currentImageAdjustments.bypass}"
        )
    }

    private fun brightnessToProgress(value: Float) =
        (BRIGHTNESS_DEFAULT_PROGRESS + value * 200f).toInt().coerceIn(0, BRIGHTNESS_MAX_PROGRESS)

    private fun contrastToProgress(value: Float) =
        ((value - 0.5f) * 100f).toInt().coerceIn(0, CONTRAST_MAX_PROGRESS)

    private fun saturationToProgress(value: Float) =
        (value * 100f).toInt().coerceIn(0, SATURATION_MAX_PROGRESS)

    private fun gammaToProgress(value: Float) =
        ((value - 0.5f) * 100f).toInt().coerceIn(0, GAMMA_MAX_PROGRESS)

    private fun connect() {
        val candidate = endpointField.text.toString().trim()
        val candidateUri = Uri.parse(candidate)
        val candidateHost = candidateUri.host?.lowercase().orEmpty()
        if (candidateUri.scheme !in SUPPORTED_INPUT_SCHEMES || candidateUri.port !in 1..65535 || !isLocalHost(candidateHost)) {
            status.text = "Informe um endereço SRT ou RTSP privado do PC"
            return
        }
        val candidateMode = candidateUri.getQueryParameter("mode")?.lowercase() ?: "caller"
        if (candidateUri.scheme == "srt" && candidateMode != "caller") {
            status.text = "Use o PC como listener e o telefone como caller"
            return
        }
        inputConnectionRequested = true
        syncKeepScreenOn()
        inputReconnectAttempts = 0
        activeInputEndpoint = candidate
        cancelInputReconnect()
        startInputConnection(isRetry = false)
    }

    private fun startInputConnection(isRetry: Boolean) {
        playerFrameMetadataCounter = 0L
        val raw = (if (isRetry) activeInputEndpoint else null)
            ?: endpointField.text.toString().trim()
        val uri = Uri.parse(raw)
        val host = uri.host?.lowercase().orEmpty()
        if (uri.scheme !in SUPPORTED_INPUT_SCHEMES || uri.port !in 1..65535 || !isLocalHost(host)) {
            status.text = "Informe um endereço SRT ou RTSP privado do PC"
            inputConnectionRequested = false
            syncKeepScreenOn()
            activeInputEndpoint = null
            cancelInputReconnect()
            return
        }
        val mode = uri.getQueryParameter("mode")?.lowercase() ?: "caller"
        if (uri.scheme == "srt" && mode != "caller") {
            status.text = "Use o PC como listener e o telefone como caller"
            inputConnectionRequested = false
            syncKeepScreenOn()
            activeInputEndpoint = null
            cancelInputReconnect()
            return
        }
        if (!isRetry) activeInputEndpoint = raw
        val decoderSurface = frameBridge.decoderSurface
        if (decoderSurface == null) {
            status.text = "Preparando o compositor de vídeo; tente novamente em instantes"
            if (!isRetry) {
                inputConnectionRequested = false
                syncKeepScreenOn()
                activeInputEndpoint = null
            }
            return
        }
        val activePlayer = player ?: return
        activePlayer.setPlaybackParameters(PlaybackParameters(1.0f))
        playerSpeedForDiagnostics = 1.0f
        playerBufferedDurationMs = 0L
        playerBufferSampleElapsedRealtimeMs = 0L
        runtimeDiagnosticsSampler.start()
        status.text = when {
            isRetry -> "Reconectando ao fluxo do PC…"
            else -> "Conectando ao PC…"
        }
        inputFps = 0.0
        inputNominalFrameRate = null
        nonMonotonicTimestampDrops = 0L
        renderTimingSummary = null
        frameBridge.resetFpsWindow()
        inputSrtMetricsSummary = if (uri.scheme == "srt") {
            "Entrada SRT: coletando estatísticas"
        } else {
            "Entrada RTSP: métricas RTP não expostas pelo Media3"
        }
        metrics.text = "Entrada ${uri.scheme.orEmpty().uppercase(Locale.US)} do PC $host:${uri.port} • aguardando vídeo"
        try {
            activePlayer.stop()
            activePlayer.clearMediaItems()
            activePlayer.setVideoSurface(decoderSurface)
            val mediaItem = MediaItem.fromUri(uri)
            val source = when (uri.scheme) {
                "srt" -> ProgressiveMediaSource.Factory(SrtDataSource.Factory(applicationContext) { snapshot ->
                    runOnUiThread {
                        if (!isFinishing && !isDestroyed && inputConnectionRequested && activeInputEndpoint == raw) {
                            inputSrtMetricsSummary = snapshot.displayText()
                            updateInputMetrics()
                        }
                    }
                })
                    .setLoadErrorHandlingPolicy(DefaultLoadErrorHandlingPolicy(0))
                    .createMediaSource(mediaItem)
                "rtsp" -> RtspMediaSource.Factory()
                    .setForceUseRtpTcp(true)
                    .setTimeoutMs(RTSP_RECEIVE_TIMEOUT_MS)
                    .createMediaSource(mediaItem)
                else -> throw IllegalArgumentException("Unsupported input transport")
            }
            recordDebugSrtEvent("input_transport=${uri.scheme} host=$host port=${uri.port}")
            activePlayer.setMediaSource(source)
            activePlayer.prepare()
            activePlayer.play()
        } catch (error: Exception) {
            status.text = "Não foi possível iniciar a conexão"
            metrics.text = error.message ?: error.javaClass.simpleName
            if (inputConnectionRequested) scheduleInputReconnect("connect_exception")
        }
    }

    private fun disconnect() {
        inputConnectionRequested = false
        runtimeDiagnosticsSampler.stop()
        runtimeDiagnosticsSummary = "Recursos do telefone: amostragem parada"
        inputSrtMetricsSummary = "Entrada SRT: desconectada"
        inputReconnectAttempts = 0
        activeInputEndpoint = null
        cancelInputReconnect()
        player?.apply {
            stop()
            clearMediaItems()
        }
        stopOutput()
        syncKeepScreenOn()
        frameBridge.resetFpsWindow()
        status.text = "Desconectado"
        inputFps = 0.0
        inputNominalFrameRate = null
        nonMonotonicTimestampDrops = 0L
        renderTimingSummary = null
        videoWidth = 0
        videoHeight = 0
        updateInputMetrics()
    }

    private fun scheduleInputReconnect(reason: String) {
        if (!inputConnectionRequested || inputReconnectRunnable != null) return
        if (inputReconnectAttempts >= RECONNECT_DELAYS_MS.size) {
            inputConnectionRequested = false
            syncKeepScreenOn()
            runtimeDiagnosticsSampler.stop()
            runtimeDiagnosticsSummary = "Recursos do telefone: amostragem parada"
            status.text = "Reconexão automática esgotada · toque Conectar para tentar novamente"
            recordDebugSrtEvent("input_reconnect_exhausted reason=$reason")
            updateInputMetrics()
            return
        }

        val attempt = inputReconnectAttempts + 1
        val delayMs = RECONNECT_DELAYS_MS[inputReconnectAttempts]
        inputReconnectAttempts = attempt
        recordDebugSrtEvent("input_reconnect_scheduled attempt=$attempt delay_ms=$delayMs reason=$reason")
        status.text = "Conexão interrompida · tentativa $attempt/${RECONNECT_DELAYS_MS.size} em ${delayMs / 1000}s"
        val retry = Runnable {
            inputReconnectRunnable = null
            if (inputConnectionRequested) startInputConnection(isRetry = true)
        }
        inputReconnectRunnable = retry
        reconnectHandler.postDelayed(retry, delayMs)
    }

    private fun cancelInputReconnect() {
        inputReconnectRunnable?.let(reconnectHandler::removeCallbacks)
        inputReconnectRunnable = null
    }

    private fun updateInputMetrics() {
        if (!this::metrics.isInitialized) return
        val resolution = if (videoWidth > 0 && videoHeight > 0) {
            "${videoWidth}×${videoHeight}"
        } else {
            "aguardando primeiro quadro"
        }
        val fps = if (inputFps > 0.0) String.format(Locale.US, "%.1f", inputFps) else "--"
        val sourceFps = inputNominalFrameRate?.toString() ?: "--"
        val outputFps = outputConfiguredFrameRate.takeIf { it > 0 }?.toString() ?: "--"
        val timing = renderTimingSummary ?: "Tempos de processamento EGL: aguardando quadros"
        val inputScheme = activeInputEndpoint?.let { Uri.parse(it).scheme }
        val inputCountersNote = if (inputScheme == "rtsp") {
            "Entrada RTSP: contadores de perda/retransmissão RTP não expostos pelo Media3."
        } else {
            "Contadores de perda/retransmissão vêm do SRT; latência ponta a ponta precisa de medidor externo."
        }
        metrics.text = "Resolução recebida: $resolution\nFPS fonte: $sourceFps · decodificados EGL: $fps · saída configurada: $outputFps\nQuadros na ponte EGL: $inputFramesDecoded · prévia: $previewFramesSubmitted · encoder: $outputFramesSubmitted\nPTS repetidos/retrocedidos ignorados no encoder: $nonMonotonicTimestampDrops\n$inputSrtMetricsSummary\n$outputSrtMetricsSummary\n$inputCountersNote\n$timing\n$runtimeDiagnosticsSummary"
    }

    private fun syncKeepScreenOn() {
        if (inputConnectionRequested || outputConnectionRequested) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    private fun resolveOutputFrameRate(): Int = inputNominalFrameRate
        ?: inputFps.takeIf { it.isFinite() && it > 0.0 }
            ?.roundToInt()
            ?.coerceIn(1, MAX_OUTPUT_FRAME_RATE)
        ?: DEFAULT_OUTPUT_FRAME_RATE

    /** Temporarily accelerates playback to drain stale frames from the progressive SRT queue. */
    private fun adjustLiveCatchUpSpeed(activePlayer: ExoPlayer) {
        val bufferedMs = activePlayer.totalBufferedDuration
        val currentSpeed = activePlayer.playbackParameters.speed
        val targetSpeed = when {
            bufferedMs >= 400L -> 1.10f
            bufferedMs >= 250L -> 1.05f
            bufferedMs <= 120L -> 1.0f
            else -> currentSpeed
        }
        if (targetSpeed != currentSpeed) {
            activePlayer.setPlaybackParameters(PlaybackParameters(targetSpeed))
            recordDebugSrtEvent("live_catchup_speed value=$targetSpeed buffered_ms=$bufferedMs")
        }
        playerSpeedForDiagnostics = targetSpeed
    }

    private fun formatFrameTiming(snapshot: FrameTimingSnapshot): String = listOf(
        "Atualização da textura p50/p95/p99 (ms): ${formatPercentiles(snapshot.textureUpdate)}",
        "Cadência pós-decoder — desvio chegada/PTS p50/p95/p99 (ms): ${formatPercentiles(snapshot.decoderCadenceVariation)}",
        "Submissão EGL ao encoder p50/p95/p99 (ms): ${formatPercentiles(snapshot.encoderSubmit)}",
        "Submissão EGL à prévia p50/p95/p99 (ms): ${formatPercentiles(snapshot.previewSubmit)}",
    ).joinToString("\n")

    private fun formatPercentiles(timing: TimingPercentiles): String {
        if (timing.sampleCount == 0) return "--"
        return listOf(timing.p50Ms, timing.p95Ms, timing.p99Ms)
            .joinToString(" / ") { value -> value?.let { String.format(Locale.US, "%.2f", it) } ?: "--" }
    }

    private fun timingDiagnostic(prefix: String, timing: TimingPercentiles): String =
        "${prefix}_samples=${timing.sampleCount} " +
            "${prefix}_p50_ms=${timing.p50Ms?.let { String.format(Locale.US, "%.3f", it) } ?: "na"} " +
            "${prefix}_p95_ms=${timing.p95Ms?.let { String.format(Locale.US, "%.3f", it) } ?: "na"} " +
            "${prefix}_p99_ms=${timing.p99Ms?.let { String.format(Locale.US, "%.3f", it) } ?: "na"}"

    private fun runSrtLoopbackProbe() {
        Thread({
            val server = SrtSocket()
            val executor = Executors.newSingleThreadExecutor()
            var caller: SrtSocket? = null
            var accepted: SrtSocket? = null
            var stage = "configure"
            try {
                server.setSockFlag(SockOpt.TRANSTYPE, Transtype.FILE)
                server.setSockFlag(SockOpt.MESSAGEAPI, false)
                recordDebugSrtEvent("loopback_listener_message_api=${server.getSockFlag(SockOpt.MESSAGEAPI)}")
                server.bind("127.0.0.1", 0)
                server.listen(1)
                recordDebugSrtEvent("loopback_listener_ready port=${server.localPort}")
                val acceptFuture = executor.submit<SrtSocket> { server.accept().first }

                val sender = SrtSocket().apply {
                    setSockFlag(SockOpt.TRANSTYPE, Transtype.FILE)
                    setSockFlag(SockOpt.MESSAGEAPI, false)
                    connect("127.0.0.1", server.localPort)
                }
                caller = sender
                recordDebugSrtEvent("loopback_caller_connected")
                val receiver = acceptFuture.get(5, TimeUnit.SECONDS)
                accepted = receiver
                recordDebugSrtEvent("loopback_accepted_message_api=${receiver.getSockFlag(SockOpt.MESSAGEAPI)}")
                recordDebugSrtEvent("loopback_listener_accepted")

                val payload = "srt-loopback".toByteArray()
                recordDebugSrtEvent("loopback_caller_message_api=${sender.getSockFlag(SockOpt.MESSAGEAPI)}")
                stage = "send_message"
                val sent = sender.send(payload)
                recordDebugSrtEvent("loopback_send_bytes=$sent")
                stage = "receive_message"
                val received = receiver.recv(payload.size)
                val passed = sent == payload.size && received.contentEquals(payload)
                val result = "loopback_${if (passed) "passed" else "failed"} mode=file message_api=false sent=$sent received=${received.size}"
                recordDebugSrtEvent(result)
                runOnUiThread {
                    status.text = if (passed) "SRT local buffer API validada" else "Falha no loopback SRT buffer API"
                    metrics.text = result
                }
            } catch (error: Exception) {
                val detail = error.message.orEmpty()
                    .replace(Regex("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b"), "<ip>")
                    .take(240)
                val result = "loopback_failed stage=$stage type=${error.javaClass.simpleName} detail=$detail"
                recordDebugSrtEvent(result)
                Log.e(TAG, result, error)
                runOnUiThread {
                    status.text = "Falha no loopback SRT buffer API"
                    metrics.text = result
                }
            } finally {
                runCatching { accepted?.close() }
                runCatching { caller?.close() }
                runCatching { server.close() }
                executor.shutdownNow()
            }
        }, "srt-loopback-probe").start()
    }

    private fun recordDebugSrtEvent(event: String) {
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) return
        runCatching {
            synchronized(DEBUG_LOG_LOCK) {
                val file = File(filesDir, "srt_diagnostics.log")
                if (file.length() > MAX_DIAGNOSTICS_BYTES) file.writeText("")
                file.appendText("${System.currentTimeMillis()} $event\n")
            }
        }
    }

    private fun safeDiagnostic(value: String?): String = value.orEmpty()
        .replace(Regex("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b"), "<ip>")
        .replace(Regex("(?i)(passphrase|streamid|token|secret)=([^&\\s]+)")) { match ->
            "${match.groupValues[1]}=<redacted>"
        }
        .replace(Regex("\\s+"), " ")
        .take(240)

    private fun diagnosticCauseChain(error: Throwable): String {
        val causes = mutableListOf<String>()
        var current: Throwable? = error
        while (current != null && causes.size < 5) {
            val message = safeDiagnostic(current.message).ifBlank { "no_message" }
            causes += "${current.javaClass.simpleName}:$message"
            current = current.cause
        }
        return causes.joinToString("<-" ).take(700)
    }

    private fun maybeStartDebugOutput() {
        if (debugOutputAutoStarted || debugOutputEndpoint.isNullOrBlank()) return
        if (videoWidth <= 0 || videoHeight <= 0 || player?.isPlaying != true) return
        debugOutputAutoStarted = true
        recordDebugSrtEvent("debug_output_autostart_requested")
        startOutput()
    }

    private fun startOutput() {
        val candidate = outputEndpointField.text.toString().trim()
        val candidateUri = Uri.parse(candidate)
        val candidateHost = candidateUri.host?.lowercase().orEmpty()
        val candidateMode = candidateUri.getQueryParameter("mode")?.lowercase()
        if (candidateUri.scheme != "srt" || candidateUri.port !in 1..65535 || !isLocalHost(candidateHost) || candidateMode != null && candidateMode != "caller") {
            outputStatus.text = "Informe o IP privado do PC e use mode=caller"
            return
        }
        outputGeneration++
        outputConnectionRequested = true
        syncKeepScreenOn()
        outputReconnectAttempts = 0
        activeOutputEndpoint = candidate
        outputWaitingForInput = false
        cancelOutputReconnect()
        startOutputAttempt(isRetry = false)
    }

    private fun startOutputAttempt(isRetry: Boolean) {
        if (outputStartInProgress) return
        val raw = (if (isRetry) activeOutputEndpoint else null)
            ?: outputEndpointField.text.toString().trim()
        val uri = Uri.parse(raw)
        val host = uri.host?.lowercase().orEmpty()
        val mode = uri.getQueryParameter("mode")?.lowercase()
        if (uri.scheme != "srt" || uri.port !in 1..65535 || !isLocalHost(host) || mode != null && mode != "caller") {
            outputStatus.text = "Informe o IP privado do PC e use mode=caller"
            if (isRetry || outputStreamer == null) {
                outputConnectionRequested = false
                syncKeepScreenOn()
            }
            return
        }
        if (!isRetry) activeOutputEndpoint = raw
        if (videoWidth <= 0 || videoHeight <= 0 || player?.isPlaying != true) {
            outputStatus.text = if (isRetry) {
                outputWaitingForInput = true
                "Retorno SRT aguardando a entrada de vídeo do PC"
            } else {
                if (outputStreamer == null) {
                    outputConnectionRequested = false
                    syncKeepScreenOn()
                } else {
                    outputWaitingForInput = true
                }
                "Conecte o PC e aguarde o primeiro quadro antes de iniciar o retorno"
            }
            return
        }
        if (inputNominalFrameRate == null && inputFps <= 0.0) {
            outputWaitingForInput = true
            outputStatus.text = "Identificando FPS do fluxo antes de configurar o retorno…"
            return
        }

        outputWaitingForInput = false
        outputStartInProgress = true
        val requestGeneration = outputGeneration
        val configuredFrameRate = resolveOutputFrameRate()
        outputConfiguredFrameRate = configuredFrameRate
        recordDebugSrtEvent("output_video_config size=${videoWidth}x$videoHeight fps=$configuredFrameRate")
        updateInputMetrics()
        outputScope.launch {
            clearOutputMonitors()
            outputStreamer?.let { previous ->
                runCatching { previous.stopStream() }
                runCatching { previous.release() }
            }
            if (!outputConnectionRequested || outputGeneration != requestGeneration) {
                outputStartInProgress = false
                if (outputConnectionRequested) startOutputAttempt(isRetry = true)
                return@launch
            }
            outputStreamer = null
            outputIsOpen = false
            outputIsStreaming = false
            outputFailure = null
            outputFramesSubmitted = 0L
            outputSrtMetricsSummary = "Saída SRT: coletando estatísticas"
            outputStatus.text = if (isRetry) "Reconectando o retorno SRT para o OBS…" else "Abrindo encoder e conexão SRT caller…"
            try {
                val sourceIsPortrait = videoHeight > videoWidth
                val deviceIsNaturallyPortrait = applicationContext.isNaturalToPortrait
                val targetRotation = if (sourceIsPortrait == deviceIsNaturallyPortrait) {
                    Surface.ROTATION_0
                } else {
                    Surface.ROTATION_90
                }
                recordDebugSrtEvent(
                    "output_target_rotation value=$targetRotation source_portrait=$sourceIsPortrait device_natural_portrait=$deviceIsNaturallyPortrait"
                )
                val streamer = VideoOnlySingleStreamer(
                    context = this@MainActivity,
                    videoSourceFactory = StreamPackSurfaceSource.Factory(frameBridge),
                    defaultRotation = targetRotation,
                )
                outputStreamer = streamer
                observeOutput(streamer)
                streamer.setVideoConfig(
                    VideoConfig(
                        startBitrate = 1_500_000,
                        resolution = Size(videoWidth, videoHeight),
                        fps = configuredFrameRate,
                    ),
                )
                if (!outputConnectionRequested || outputGeneration != requestGeneration) {
                    clearOutputMonitors()
                    outputStreamer = null
                    runCatching { streamer.release() }
                    outputStartInProgress = false
                    if (outputConnectionRequested) startOutputAttempt(isRetry = true)
                    return@launch
                }
                val outputLatencyMicroseconds = DEFAULT_SRT_LATENCY_MS * 1_000
                val outputDescriptorUrl = if (uri.getQueryParameter("latency") == null) {
                    uri.buildUpon()
                        .appendQueryParameter("latency", outputLatencyMicroseconds.toString())
                        .build()
                        .toString()
                } else {
                    raw
                }
                recordDebugSrtEvent("output_srt_latency_us=${Uri.parse(outputDescriptorUrl).getQueryParameter("latency")}")
                streamer.startStream(SrtMediaDescriptor(outputDescriptorUrl))
                outputStartInProgress = false
                if (!outputConnectionRequested || outputGeneration != requestGeneration) {
                    if (outputStreamer === streamer) outputStreamer = null
                    clearOutputMonitors()
                    runCatching { streamer.stopStream() }
                    runCatching { streamer.release() }
                    if (outputConnectionRequested) startOutputAttempt(isRetry = true)
                    return@launch
                }
                recordDebugSrtEvent("output_start_returned")
                refreshOutputStatus(streamer)
            } catch (error: Exception) {
                outputStartInProgress = false
                val detail = "${error.javaClass.simpleName}: ${safeDiagnostic(error.message)}"
                recordDebugSrtEvent("output_start_failed detail=$detail")
                clearOutputMonitors()
                outputStreamer?.let { runCatching { it.release() } }
                outputStreamer = null
                if (!outputConnectionRequested || outputGeneration != requestGeneration) {
                    outputFailure = null
                    if (outputConnectionRequested) {
                        startOutputAttempt(isRetry = true)
                    } else {
                        outputStatus.text = "Parado"
                    }
                    return@launch
                }
                outputFailure = detail
                outputStatus.text = "Falha ao iniciar saída SRT: $detail"
                scheduleOutputReconnect("start_exception")
            }
        }
    }

    private fun observeOutput(streamer: VideoOnlySingleStreamer) {
        outputMonitorJobs += outputScope.launch {
            streamer.isOpenFlow.collect { isOpen ->
                if (outputStreamer !== streamer) return@collect
                val wasOpen = outputIsOpen
                outputIsOpen = isOpen
                if (outputIsOpen && outputIsStreaming) outputReconnectAttempts = 0
                recordDebugSrtEvent("output_open value=$isOpen")
                refreshOutputStatus(streamer)
                if (wasOpen && !isOpen && outputConnectionRequested) {
                    scheduleOutputReconnect("socket_closed")
                }
            }
        }
        outputMonitorJobs += outputScope.launch {
            streamer.isStreamingFlow.collect { isStreaming ->
                if (outputStreamer !== streamer) return@collect
                val wasStreaming = outputIsStreaming
                outputIsStreaming = isStreaming
                if (outputIsOpen && outputIsStreaming) outputReconnectAttempts = 0
                recordDebugSrtEvent("output_streaming value=$isStreaming")
                refreshOutputStatus(streamer)
                if (wasStreaming && !isStreaming && outputConnectionRequested) {
                    scheduleOutputReconnect("stream_stopped")
                }
            }
        }
        outputMonitorJobs += outputScope.launch {
            streamer.throwableFlow.collect { error ->
                if (outputStreamer !== streamer) return@collect
                if (error != null) {
                    outputFailure = "${error.javaClass.simpleName}: ${safeDiagnostic(error.message)}"
                    recordDebugSrtEvent("output_async_error detail=$outputFailure")
                    refreshOutputStatus(streamer)
                    if (outputConnectionRequested) scheduleOutputReconnect("stream_error")
                }
            }
        }
        outputMonitorJobs += outputScope.launch {
            val rttVariationTracker = SrtRttVariationTracker()
            while (isActive && outputStreamer === streamer) {
                val snapshot = withContext(Dispatchers.IO) {
                    runCatching {
                        val endpointMetrics = (streamer.endpoint as? WithEndpointMetrics<*>)?.metrics
                        val rawMetrics = endpointMetrics?.rawMetrics as? SrtRawMetrics
                        rawMetrics?.bstatsOrNull(false)?.let { stats ->
                            stats.toSrtSendMetrics(rttVariationTracker.sample(stats.msRTT))
                        }
                    }
                        .getOrNull()
                }
                if (snapshot != null) {
                    outputSrtMetricsSummary = snapshot.displayText()
                    recordDebugSrtEvent(snapshot.diagnosticEvent())
                    updateInputMetrics()
                    refreshOutputStatus(streamer)
                }
                delay(SRT_METRICS_SAMPLE_INTERVAL_MS)
            }
        }
    }

    private fun maybeResumeOutput() {
        if (!outputConnectionRequested || outputStartInProgress || outputReconnectRunnable != null) return
        if (!outputWaitingForInput && outputStreamer != null) return
        if (videoWidth <= 0 || videoHeight <= 0 || player?.isPlaying != true) return
        recordDebugSrtEvent("output_resume_after_input_ready")
        startOutputAttempt(isRetry = true)
    }

    private fun scheduleOutputReconnect(reason: String) {
        if (!outputConnectionRequested || outputReconnectRunnable != null) return
        if (outputReconnectAttempts >= RECONNECT_DELAYS_MS.size) {
            outputConnectionRequested = false
            syncKeepScreenOn()
            outputWaitingForInput = false
            outputStatus.text = "Reconexão do retorno esgotada · toque Iniciar retorno para tentar novamente"
            recordDebugSrtEvent("output_reconnect_exhausted reason=$reason")
            return
        }

        val attempt = outputReconnectAttempts + 1
        val delayMs = RECONNECT_DELAYS_MS[outputReconnectAttempts]
        outputReconnectAttempts = attempt
        recordDebugSrtEvent("output_reconnect_scheduled attempt=$attempt delay_ms=$delayMs reason=$reason")
        outputStatus.text = "Retorno interrompido · tentativa $attempt/${RECONNECT_DELAYS_MS.size} em ${delayMs / 1000}s"
        val retry = Runnable {
            outputReconnectRunnable = null
            if (outputConnectionRequested) startOutputAttempt(isRetry = true)
        }
        outputReconnectRunnable = retry
        reconnectHandler.postDelayed(retry, delayMs)
    }

    private fun cancelOutputReconnect() {
        outputReconnectRunnable?.let(reconnectHandler::removeCallbacks)
        outputReconnectRunnable = null
    }

    private fun refreshOutputStatus(streamer: VideoOnlySingleStreamer) {
        if (outputStreamer !== streamer || !this::outputStatus.isInitialized) return
        outputStatus.text = when {
            outputFailure != null -> "Falha na saída SRT: $outputFailure"
            outputIsOpen && outputIsStreaming && outputFramesSubmitted > 0L ->
                "Stream ativo · $outputFramesSubmitted quadros submetidos à superfície do encoder · confirme no PC\n$outputSrtMetricsSummary"
            outputIsOpen && outputIsStreaming -> "SRT ativo · aguardando quadros na superfície do encoder"
            outputIsOpen -> "Conectado ao receptor do PC · iniciando encoder"
            else -> "Conectando ao receptor SRT do PC…"
        }
    }

    private fun clearOutputMonitors() {
        outputMonitorJobs.forEach(Job::cancel)
        outputMonitorJobs.clear()
    }

    private fun stopOutput() {
        outputGeneration++
        outputConnectionRequested = false
        syncKeepScreenOn()
        outputReconnectAttempts = 0
        outputWaitingForInput = false
        activeOutputEndpoint = null
        cancelOutputReconnect()
        val active = outputStreamer
        outputStreamer = null
        outputStartInProgress = false
        clearOutputMonitors()
        outputIsOpen = false
        outputIsStreaming = false
        outputFailure = null
        outputFramesSubmitted = 0L
        outputConfiguredFrameRate = 0
        outputSrtMetricsSummary = "Saída SRT: desconectada"
        updateInputMetrics()
        if (active == null) {
            if (this::outputStatus.isInitialized) outputStatus.text = "Parado"
            return
        }
        outputScope.launch {
            outputStatus.text = "Parando saída SRT…"
            runCatching { active.stopStream() }
            runCatching { active.release() }
            outputStatus.text = "Parado"
        }
    }

    private fun isLocalHost(host: String): Boolean {
        if (host == "localhost" || host.endsWith(".local")) return true
        if (host == "::1" || host.startsWith("fc") || host.startsWith("fd") || host.startsWith("fe80:")) return true
        val octets = host.split('.').mapNotNull(String::toIntOrNull)
        if (octets.size != 4 || octets.any { it !in 0..255 }) return false
        val a = octets[0]
        val b = octets[1]
        return a == 10 || a == 127 || (a == 169 && b == 254) ||
            (a == 172 && b in 16..31) || (a == 192 && b == 168)
    }

    private fun card() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(16), dp(15), dp(16), dp(15))
        background = android.graphics.drawable.GradientDrawable().apply {
            setColor(CARD)
            cornerRadius = dp(14).toFloat()
        }
    }

    private fun button(textValue: String, action: () -> Unit) = Button(this).apply {
        text = textValue
        textSize = 13f
        isAllCaps = false
        setTextColor(Color.WHITE)
        setBackgroundColor(ACCENT)
        setOnClickListener { action() }
    }

    private fun label(value: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        setTextColor(color)
        gravity = Gravity.START
        if (bold) setTypeface(typeface, android.graphics.Typeface.BOLD)
    }

    private fun matchWrap() = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
    )

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    companion object {
        const val ACTION_DEBUG_CONNECT = "com.codingbr.snapdragonweblab.DEBUG_CONNECT"
        const val ACTION_DEBUG_SRT_LOOPBACK = "com.codingbr.snapdragonweblab.DEBUG_SRT_LOOPBACK"
        const val EXTRA_DEBUG_INPUT_ENDPOINT = "debug_input_endpoint"
        const val EXTRA_DEBUG_OUTPUT_ENDPOINT = "debug_output_endpoint"
        private const val DEFAULT_SRT_LATENCY_MS = 30
        private const val DEFAULT_OUTPUT_FRAME_RATE = 30
        private const val MAX_OUTPUT_FRAME_RATE = 60
        private const val TAG = "SnapdragonWebcam"
        private const val MAX_DIAGNOSTICS_BYTES = 512 * 1024L
        private const val PLAYER_FRAME_METADATA_SAMPLE_INTERVAL = 5L
        private const val SRT_METRICS_SAMPLE_INTERVAL_MS = 1_000L
        private const val RTSP_RECEIVE_TIMEOUT_MS = 4_000L
        private val SUPPORTED_INPUT_SCHEMES = setOf("srt", "rtsp")
        private const val BRIGHTNESS_MAX_PROGRESS = 100
        private const val BRIGHTNESS_DEFAULT_PROGRESS = 50
        private const val CONTRAST_MAX_PROGRESS = 150
        private const val CONTRAST_DEFAULT_PROGRESS = 50
        private const val SATURATION_MAX_PROGRESS = 200
        private const val SATURATION_DEFAULT_PROGRESS = 100
        private const val GAMMA_MAX_PROGRESS = 150
        private const val GAMMA_DEFAULT_PROGRESS = 50
        private val RECONNECT_DELAYS_MS = longArrayOf(1_000L, 2_000L, 4_000L, 8_000L, 15_000L)
        private val DEBUG_LOG_LOCK = Any()
        private const val BACKGROUND = 0xFF08121B.toInt()
        private const val CARD = 0xFF111F2A.toInt()
        private const val MUTED = 0xFF9AB8C2.toInt()
        private const val ACCENT = 0xFF00747E.toInt()
    }
}
