package com.codingbr.snapdragonweblab

import android.app.Activity
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

class MainActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < 35) {
            window.statusBarColor = BACKGROUND
            window.navigationBarColor = BACKGROUND
        }
        setContentView(buildScreen())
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
        content.addView(label("Processador remoto REDMAGIC", 25f, Color.WHITE, bold = true).apply {
            setPadding(0, dp(8), 0, dp(18))
        }, matchWrap())

        val statusCard = card()
        statusCard.addView(label("STATUS", 11f, MUTED, bold = true), matchWrap())
        statusCard.addView(label("Aguardando o agente do PC", 17f, Color.WHITE, bold = true).apply {
            setPadding(0, dp(7), 0, dp(4))
        }, matchWrap())
        statusCard.addView(label("Nenhum fluxo de vídeo conectado", 13f, MUTED), matchWrap())
        content.addView(statusCard, matchWrap().apply { bottomMargin = dp(12) })

        val flowCard = card()
        flowCard.addView(label("FLUXO DE TRABALHO", 11f, MUTED, bold = true), matchWrap())
        listOf(
            "1  Webcam USB conectada ao computador",
            "2  O PC envia os quadros ao telefone",
            "3  O REDMAGIC processa e devolve ao OBS",
        ).forEach { step ->
            flowCard.addView(label(step, 14f, Color.WHITE).apply { setPadding(0, dp(12), 0, 0) }, matchWrap())
        }
        content.addView(flowCard, matchWrap().apply { bottomMargin = dp(12) })

        val metricsCard = card()
        metricsCard.addView(label("DIAGNÓSTICO", 11f, MUTED, bold = true), matchWrap())
        metricsCard.addView(label("Quadros recebidos: 0\nFPS: --\nLatência: --", 14f, Color.WHITE).apply {
            setPadding(0, dp(10), 0, 0)
        }, matchWrap())
        content.addView(metricsCard, matchWrap())

        content.addView(label(
            "A câmera interna do telefone não é usada. A webcam externa não deve ser conectada ao USB do telefone.",
            12f,
            MUTED,
        ).apply { setPadding(dp(2), dp(16), dp(2), 0) }, matchWrap())

        return ScrollView(this).apply {
            isFillViewport = true
            addView(content, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
    }

    private fun card() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(16), dp(15), dp(16), dp(15))
        background = android.graphics.drawable.GradientDrawable().apply {
            setColor(CARD)
            cornerRadius = dp(14).toFloat()
        }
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
    }
}
