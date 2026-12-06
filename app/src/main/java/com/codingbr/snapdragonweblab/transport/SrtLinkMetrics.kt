package com.codingbr.snapdragonweblab.transport

import io.github.thibaultbee.srtdroid.core.models.Stats
import java.util.Locale
import kotlin.math.abs

/** Snapshot of the native SRT socket counters for one direction of the video path. */
data class SrtLinkMetricsSnapshot(
    val direction: String,
    val rateMbps: Double,
    val estimatedBandwidthMbps: Double,
    val rttMs: Double,
    val rttVariationEwmaMs: Double?,
    val lostPacketsTotal: Long,
    val retransmittedPacketsTotal: Long,
    val droppedPacketsTotal: Long,
    val bufferMs: Int,
    val tsbpdDelayMs: Int,
) {
    fun displayText(): String =
        "$direction: fluxo ${number(rateMbps)} Mb/s · banda estimada ${number(estimatedBandwidthMbps)} Mb/s · " +
            "RTT ${number(rttMs)} ms · variação RTT EWMA ${rttVariationEwmaMs?.let(::number) ?: "aguardando"} ms · " +
            "perdas acum. $lostPacketsTotal · retrans. acum. $retransmittedPacketsTotal · " +
            "descartes acum. $droppedPacketsTotal · fila $bufferMs ms · TSBPD $tsbpdDelayMs ms"

    fun diagnosticEvent(): String {
        val prefix = if (direction == INPUT_LABEL) "srt_input_stats" else "srt_output_stats"
        val variation = rttVariationEwmaMs?.let(::number) ?: "na"
        return "$prefix rate_mbps=${number(rateMbps)} estimated_bandwidth_mbps=${number(estimatedBandwidthMbps)} " +
            "rtt_ms=${number(rttMs)} rtt_variation_ewma_ms=$variation " +
            "lost_packets_total=$lostPacketsTotal retransmitted_packets_total=$retransmittedPacketsTotal " +
            "dropped_packets_total=$droppedPacketsTotal buffer_ms=$bufferMs tsbpd_delay_ms=$tsbpdDelayMs"
    }

    private fun number(value: Double): String =
        if (value.isFinite()) String.format(Locale.US, "%.2f", value) else "na"

    companion object {
        const val INPUT_LABEL = "Entrada SRT"
        const val OUTPUT_LABEL = "Saída SRT"
    }
}

/** EWMA of absolute changes between one-second SRT RTT samples; this is not packet-level jitter. */
class SrtRttVariationTracker {
    private var previousRttMs: Double? = null
    private var variationEwmaMs: Double? = null

    fun sample(rttMs: Double): Double? {
        if (!rttMs.isFinite() || rttMs < 0.0) return variationEwmaMs
        val previous = previousRttMs
        previousRttMs = rttMs
        if (previous != null) {
            val delta = abs(rttMs - previous)
            variationEwmaMs = variationEwmaMs?.let { it + (delta - it) / EWMA_DIVISOR } ?: delta
        }
        return variationEwmaMs
    }

    private companion object {
        const val EWMA_DIVISOR = 16.0
    }
}

fun Stats.toSrtReceiveMetrics(rttVariationEwmaMs: Double?) = SrtLinkMetricsSnapshot(
    direction = SrtLinkMetricsSnapshot.INPUT_LABEL,
    rateMbps = mbpsRecvRate,
    estimatedBandwidthMbps = mbpsBandwidth,
    rttMs = msRTT,
    rttVariationEwmaMs = rttVariationEwmaMs,
    lostPacketsTotal = pktRcvLossTotal.toLong(),
    retransmittedPacketsTotal = pktRetransTotal.toLong(),
    droppedPacketsTotal = pktRcvDropTotal.toLong(),
    bufferMs = msRcvBuf,
    tsbpdDelayMs = msRcvTsbPdDelay,
)

fun Stats.toSrtSendMetrics(rttVariationEwmaMs: Double?) = SrtLinkMetricsSnapshot(
    direction = SrtLinkMetricsSnapshot.OUTPUT_LABEL,
    rateMbps = mbpsSendRate,
    estimatedBandwidthMbps = mbpsBandwidth,
    rttMs = msRTT,
    rttVariationEwmaMs = rttVariationEwmaMs,
    lostPacketsTotal = pktSndLossTotal.toLong(),
    retransmittedPacketsTotal = pktRetransTotal.toLong(),
    droppedPacketsTotal = pktSndDropTotal.toLong(),
    bufferMs = msSndBuf,
    tsbpdDelayMs = msSndTsbPdDelay,
)
