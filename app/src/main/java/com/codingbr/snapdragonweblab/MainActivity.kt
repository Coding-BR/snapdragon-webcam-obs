package com.codingbr.snapdragonweblab

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.SurfaceTexture
import android.os.Bundle
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.view.Gravity
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Locale

class MainActivity : Activity(), FrameSourceListener, TextureView.SurfaceTextureListener {
    private lateinit var preview: TextureView
    private lateinit var status: TextView
    private lateinit var metrics: TextView
    private lateinit var startButton: Button
    private lateinit var cameraThread: HandlerThread
    private lateinit var source: Camera2PhoneSource
    private var userPaused = false
    private var permissionRequested = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < 35) {
            window.statusBarColor = Color.rgb(8, 18, 27)
            window.navigationBarColor = Color.rgb(8, 18, 27)
        }

        cameraThread = HandlerThread("phone-camera-capture").apply { start() }
        preview = TextureView(this).apply { surfaceTextureListener = this@MainActivity }
        source = Camera2PhoneSource(this, preview, Handler(cameraThread.looper), this)
        setContentView(buildScreen())
    }

    override fun onResume() {
        super.onResume()
        if (!userPaused) ensurePermissionAndStart()
    }

    override fun onPause() {
        source.stop()
        super.onPause()
    }

    override fun onDestroy() {
        source.shutdown()
        cameraThread.quitSafely()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CAMERA_PERMISSION_REQUEST) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            userPaused = false
            startCaptureIfReady()
        } else {
            permissionRequested = false
            onSourceState("Permissão negada. A câmera não será aberta.")
        }
    }

    override fun onSourceState(message: String) {
        status.text = message
    }

    override fun onFrameMetrics(metrics: FrameMetrics) {
        this.metrics.text = String.format(
            Locale.US,
            "FPS da análise: %.1f     p95 intervalo: %.1f ms\nQuadro YUV: %d×%d     luminância média: %.0f/255\nQuadros analisados: %d",
            metrics.fps,
            metrics.p95IntervalMs,
            metrics.width,
            metrics.height,
            metrics.meanLuma,
            metrics.frameCount,
        )
    }

    override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) {
        if (!userPaused && hasCameraPermission()) source.start(surface, width, height)
    }

    override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) {
        if (!userPaused && hasCameraPermission()) source.start(surface, width, height)
    }

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean {
        source.stop()
        return true
    }

    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit

    private fun buildScreen(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(12), dp(16), dp(12))
            setBackgroundColor(Color.rgb(8, 18, 27))
        }
        root.setOnApplyWindowInsetsListener { view, insets ->
            val left: Int
            val top: Int
            val right: Int
            val bottom: Int
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val safeInsets = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                left = safeInsets.left
                top = safeInsets.top
                right = safeInsets.right
                bottom = safeInsets.bottom
            } else {
                left = insets.systemWindowInsetLeft
                top = insets.systemWindowInsetTop
                right = insets.systemWindowInsetRight
                bottom = insets.systemWindowInsetBottom
            }
            view.setPadding(dp(16) + left, dp(12) + top, dp(16) + right, dp(12) + bottom)
            insets
        }
        root.post { root.requestApplyInsets() }
        val title = text("SNAPDRAGON WEBCAM LAB", 18f, Color.WHITE, bold = true)
        root.addView(title, matchWrap())
        root.addView(text("Protótipo local • fonte temporária: câmera do telefone", 13f, Color.rgb(150, 184, 194)), matchWrap())

        status = text("Preparando câmera…", 13f, Color.rgb(201, 225, 227))
        status.setPadding(dp(12), dp(10), dp(12), dp(10))
        status.background = rounded(Color.rgb(17, 43, 52), dp(10))
        val statusParams = matchWrap().apply { topMargin = dp(12); bottomMargin = dp(10) }
        root.addView(status, statusParams)

        val controls = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        startButton = button("Pausar") {
            if (userPaused) {
                userPaused = false
                startButton.text = "Pausar"
                ensurePermissionAndStart()
            } else {
                userPaused = true
                source.stop()
                startButton.text = "Iniciar"
                metrics.text = "Captura pausada. Nenhum quadro foi gravado."
            }
        }
        controls.addView(startButton, LinearLayout.LayoutParams(0, dp(48), 1f))
        val switchButton = button("Alternar câmera") { source.switchLens() }
        controls.addView(switchButton, LinearLayout.LayoutParams(0, dp(48), 1f).apply { marginStart = dp(8) })
        root.addView(controls, matchWrap())

        val previewContainer = LinearLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            gravity = Gravity.CENTER
        }
        previewContainer.addView(preview, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT,
        ))
        root.addView(previewContainer, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            0,
            1f,
        ).apply { topMargin = dp(10); bottomMargin = dp(10) })

        metrics = text("Aguardando o primeiro quadro…", 13f, Color.WHITE)
        metrics.setPadding(dp(12), dp(12), dp(12), dp(12))
        metrics.background = rounded(Color.rgb(17, 31, 42), dp(10))
        root.addView(metrics, matchWrap())
        val note = text("Somente prévia e métricas em memória. Sem gravação, rede, root ou upload.", 11f, Color.rgb(150, 184, 194))
        note.setPadding(dp(2), dp(10), dp(2), 0)
        root.addView(note, matchWrap())
        return root
    }

    private fun ensurePermissionAndStart() {
        if (hasCameraPermission()) {
            if (preview.isAvailable) startCaptureIfReady()
            return
        }
        if (!permissionRequested) {
            permissionRequested = true
            requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_PERMISSION_REQUEST)
        }
        status.text = "Aguardando a permissão da câmera do Android…"
    }

    private fun startCaptureIfReady() {
        if (!userPaused && preview.isAvailable && hasCameraPermission()) {
            preview.surfaceTexture?.let { surfaceTexture ->
                source.start(surfaceTexture, preview.width, preview.height)
            }
        }
    }

    private fun hasCameraPermission(): Boolean =
        checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun button(label: String, action: () -> Unit): Button = Button(this).apply {
        text = label
        textSize = 13f
        isAllCaps = false
        setTextColor(Color.WHITE)
        setBackgroundColor(Color.rgb(0, 116, 126))
        setOnClickListener { action() }
    }

    private fun text(value: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        setTextColor(color)
        if (bold) setTypeface(typeface, android.graphics.Typeface.BOLD)
    }

    private fun rounded(color: Int, radius: Int) = android.graphics.drawable.GradientDrawable().apply {
        setColor(color)
        cornerRadius = radius.toFloat()
    }

    private fun matchWrap() = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
    )

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    companion object {
        private const val CAMERA_PERMISSION_REQUEST = 301
    }
}
