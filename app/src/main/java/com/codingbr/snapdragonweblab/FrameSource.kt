package com.codingbr.snapdragonweblab

import android.graphics.SurfaceTexture

/** Boundary between a camera backend and the local preview/diagnostic UI. */
interface FrameSource {
    fun start(surfaceTexture: SurfaceTexture, viewWidth: Int, viewHeight: Int)
    fun stop()
    fun switchLens()
}

data class FrameMetrics(
    val width: Int,
    val height: Int,
    val fps: Double,
    val p95IntervalMs: Double,
    val meanLuma: Double,
    val frameCount: Long,
)

interface FrameSourceListener {
    fun onSourceState(message: String)
    fun onFrameMetrics(metrics: FrameMetrics)
}
