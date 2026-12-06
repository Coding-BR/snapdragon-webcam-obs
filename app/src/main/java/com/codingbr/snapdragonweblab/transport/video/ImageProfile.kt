package com.codingbr.snapdragonweblab.transport.video

/** Simple GPU color controls shared by the phone preview and encoded return. */
data class ImageAdjustments(
    val brightness: Float,
    val contrast: Float,
    val saturation: Float,
    val gamma: Float,
    val bypass: Boolean,
) {
    init {
        require(brightness.isFinite() && brightness in MIN_BRIGHTNESS..MAX_BRIGHTNESS)
        require(contrast.isFinite() && contrast in MIN_CONTRAST..MAX_CONTRAST)
        require(saturation.isFinite() && saturation in MIN_SATURATION..MAX_SATURATION)
        require(gamma.isFinite() && gamma in MIN_GAMMA..MAX_GAMMA)
    }

    companion object {
        const val MIN_BRIGHTNESS = -0.25f
        const val MAX_BRIGHTNESS = 0.25f
        const val MIN_CONTRAST = 0.5f
        const val MAX_CONTRAST = 2.0f
        const val MIN_SATURATION = 0.0f
        const val MAX_SATURATION = 2.0f
        const val MIN_GAMMA = 0.5f
        const val MAX_GAMMA = 2.0f

        val ORIGINAL = ImageAdjustments(0f, 1f, 1f, 1f, bypass = true)
        val MANUAL_NEUTRAL = ImageAdjustments(0f, 1f, 1f, 1f, bypass = false)
    }
}

enum class ImageProfile(
    val displayName: String,
    val adjustments: ImageAdjustments,
) {
    ORIGINAL("Original (bypass)", ImageAdjustments.ORIGINAL),
    NATURAL("Natural", ImageAdjustments(0.01f, 1.05f, 1.04f, 1f, bypass = false)),
    LOW_LIGHT("Pouca luz", ImageAdjustments(0.06f, 1.08f, 0.94f, 1.15f, bypass = false)),
    STUDIO("Estúdio", ImageAdjustments(0.01f, 1.12f, 1.08f, 1f, bypass = false)),
    MANUAL("Manual", ImageAdjustments.MANUAL_NEUTRAL),
}
