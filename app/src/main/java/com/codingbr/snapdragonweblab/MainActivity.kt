package com.codingbr.snapdragonweblab

import android.app.Activity
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.ui.PlayerView
import com.codingbr.snapdragonweblab.transport.SrtDataSource

class MainActivity : Activity() {
    private lateinit var playerView: PlayerView
    private lateinit var endpointField: EditText
    private lateinit var status: TextView
    private lateinit var metrics: TextView
    private var player: ExoPlayer? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < 35) {
            window.statusBarColor = BACKGROUND
            window.navigationBarColor = BACKGROUND
        }
        player = ExoPlayer.Builder(this).build().also { exoPlayer ->
            exoPlayer.addListener(object : Player.Listener {
                override fun onPlaybackStateChanged(playbackState: Int) {
                    status.text = when (playbackState) {
                        Player.STATE_BUFFERING -> "Abrindo ou aguardando o fluxo SRT…"
                        Player.STATE_READY -> if (exoPlayer.isPlaying) "Recebendo vídeo do PC" else "Conectado; aguardando reprodução"
                        Player.STATE_ENDED -> "O fluxo do PC foi encerrado"
                        else -> "Desconectado"
                    }
                }

                override fun onIsPlayingChanged(isPlaying: Boolean) {
                    if (isPlaying) status.text = "Recebendo vídeo do PC"
                }

                override fun onVideoSizeChanged(videoSize: VideoSize) {
                    if (videoSize.width > 0 && videoSize.height > 0) {
                        metrics.text = "Resolução recebida: ${videoSize.width}×${videoSize.height}\nFPS: ainda não medido\nProcessamento/saída OBS: pendentes"
                    }
                }

                override fun onPlayerError(error: PlaybackException) {
                    status.text = "Falha ao receber SRT: ${error.errorCodeName}"
                    metrics.text = error.message ?: "Verifique o endereço do PC e a rede local."
                }
            })
        }
        setContentView(buildScreen())
        playerView.player = player
    }

    override fun onDestroy() {
        playerView.player = null
        player?.release()
        player = null
        super.onDestroy()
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
        endpointField = EditText(this).apply {
            hint = "srt://IP_LOCAL:9998?mode=listener"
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

        status = label("Desconectado", 14f, Color.WHITE, bold = true).apply {
            setPadding(0, dp(12), 0, dp(8))
        }
        connectionCard.addView(status, matchWrap())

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

        playerView = PlayerView(this).apply {
            useController = true
            setBackgroundColor(Color.BLACK)
            setShutterBackgroundColor(Color.BLACK)
        }
        content.addView(playerView, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            dp(220),
        ).apply { bottomMargin = dp(12) })

        val metricsCard = card()
        metricsCard.addView(label("DIAGNÓSTICO", 11f, MUTED, bold = true), matchWrap())
        metrics = label("Resolução: aguardando primeiro quadro\nFPS: --\nPerdas/latência: ainda não medidos", 13f, Color.WHITE).apply {
            setPadding(0, dp(10), 0, 0)
        }
        metricsCard.addView(metrics, matchWrap())
        content.addView(metricsCard, matchWrap().apply { bottomMargin = dp(12) })

        content.addView(label(
            "A webcam conecta ao PC. O telefone recebe o fluxo pela rede local; não usa a câmera interna nem a porta USB para a webcam. Teste mode=listener no telefone com o PC em caller para evitar listener no Windows. A composição e o retorno ao OBS ainda estão em implementação.",
            12f,
            MUTED,
        ), matchWrap())

        return ScrollView(this).apply {
            isFillViewport = true
            addView(content, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
    }

    private fun connect() {
        val raw = endpointField.text.toString().trim()
        val uri = Uri.parse(raw)
        val host = uri.host?.lowercase().orEmpty()
        if (uri.scheme != "srt" || uri.port !in 1..65535 || !isLocalHost(host)) {
            status.text = "Informe um endereço SRT privado do PC ou do telefone"
            return
        }
        val mode = uri.getQueryParameter("mode")?.lowercase() ?: "caller"
        if (mode != "caller" && mode != "listener") {
            status.text = "Use mode=caller ou mode=listener"
            return
        }
        val activePlayer = player ?: return
        status.text = if (mode == "listener") "Abrindo listener local…" else "Conectando ao PC…"
        metrics.text = if (mode == "listener") {
            "PC caller → $host:${uri.port} • aguardando MPEG-TS"
        } else {
            "Android caller → $host:${uri.port} • aguardando MPEG-TS"
        }
        try {
            activePlayer.stop()
            val source = ProgressiveMediaSource.Factory(SrtDataSource.Factory())
                .createMediaSource(MediaItem.fromUri(uri))
            activePlayer.setMediaSource(source)
            activePlayer.prepare()
            activePlayer.play()
        } catch (error: Exception) {
            status.text = "Não foi possível iniciar a conexão"
            metrics.text = error.message ?: error.javaClass.simpleName
        }
    }

    private fun disconnect() {
        player?.stop()
        status.text = "Desconectado"
        metrics.text = "Resolução: aguardando primeiro quadro\nFPS: --\nPerdas/latência: ainda não medidos"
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
        private const val BACKGROUND = 0xFF08121B.toInt()
        private const val CARD = 0xFF111F2A.toInt()
        private const val MUTED = 0xFF9AB8C2.toInt()
        private const val ACCENT = 0xFF00747E.toInt()
    }
}
