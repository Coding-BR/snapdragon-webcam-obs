/*
 * Adapted from AndroidSrtPlayer's SrtDataSource.
 * Copyright (C) 2021 Thibault B.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
package com.codingbr.snapdragonweblab.transport

import android.content.Context
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.C
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DataSource
import io.github.thibaultbee.srtdroid.core.enums.SockOpt
import io.github.thibaultbee.srtdroid.core.enums.Transtype
import io.github.thibaultbee.srtdroid.core.extensions.connect
import io.github.thibaultbee.srtdroid.core.models.MsgCtrl
import io.github.thibaultbee.srtdroid.core.models.SrtSocket
import io.github.thibaultbee.srtdroid.core.models.SrtUrl
import java.io.File
import java.io.IOException

/** Reads MPEG-TS packets from a live SRT caller or single-client listener. */
class SrtDataSource(
    private val diagnosticsFile: File?,
    private val onNetworkMetrics: (SrtLinkMetricsSnapshot) -> Unit,
) : BaseDataSource(true) {
    private var socket: SrtSocket? = null
    private var uri: Uri? = null
    private var packet = ByteArray(0)
    private var packetOffset = 0
    private var opened = false
    private var loggedFirstPacket = false
    private var lastMetricsSampleElapsedMs = 0L
    private val rttVariationTracker = SrtRttVariationTracker()

    override fun open(dataSpec: DataSpec): Long {
        transferInitializing(dataSpec)
        var stage = "parse_url"
        try {
            val parsedUrl = SrtUrl(dataSpec.uri)
            require(parsedUrl.transtype == null || parsedUrl.transtype == Transtype.LIVE) {
                "Only live SRT mode is supported"
            }
            val srtUrl = parsedUrl.copy(
                transtype = Transtype.LIVE,
                enableMessageApi = true,
                latencyInMs = parsedUrl.latencyInMs ?: DEFAULT_SRT_LATENCY_MS,
            )
            require(srtUrl.payloadSize == null || srtUrl.payloadSize == TS_PAYLOAD_SIZE) {
                "SRT MPEG-TS payload size must be $TS_PAYLOAD_SIZE bytes"
            }
            require(srtUrl.mode == null || srtUrl.mode == SrtUrl.Mode.CALLER) {
                "The phone connects as an SRT caller; run the PC as listener"
            }

            val mode = SrtUrl.Mode.CALLER
            record("open_begin mode=${mode.value} port=${srtUrl.port} type=live message_api=true latency_ms=${srtUrl.latencyInMs ?: "default"} payload_size=${srtUrl.payloadSize ?: "default"}")
            Log.i(
                TAG,
                "open_begin mode=${mode.value} port=${srtUrl.port} latency_ms=${srtUrl.latencyInMs ?: "default"} payload_size=${srtUrl.payloadSize ?: "default"}"
            )
            stage = "caller_connect"
            val caller = SrtSocket()
            socket = caller
            caller.connect(srtUrl)
            val negotiatedReceiverLatencyMs = runCatching {
                caller.getSockFlag(SockOpt.RCVLATENCY) as? Int
            }.getOrNull()
            val negotiatedPeerLatencyMs = runCatching {
                caller.getSockFlag(SockOpt.PEERLATENCY) as? Int
            }.getOrNull()
            val connectionEvent = "caller_connected requested_latency_ms=${srtUrl.latencyInMs ?: "na"} " +
                "negotiated_receiver_latency_ms=${negotiatedReceiverLatencyMs ?: "na"} " +
                "negotiated_peer_latency_ms=${negotiatedPeerLatencyMs ?: "na"}"
            record(connectionEvent)
            Log.i(TAG, connectionEvent)
            uri = Uri.parse(srtUrl.srtUri.toString())
            opened = true
            transferStarted(dataSpec)
            record("source_opened mode=${mode.value}")
            return C.LENGTH_UNSET.toLong()
        } catch (error: Exception) {
            val detail = error.message.orEmpty()
                .replace(Regex("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b"), "<ip>")
                .take(240)
            record("open_failed stage=$stage type=${error.javaClass.simpleName} detail=$detail")
            Log.e(TAG, "open_failed stage=$stage type=${error.javaClass.simpleName}", error)
            closeSockets()
            throw IOException("Could not open SRT stream", error)
        }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        val activeSocket = socket ?: throw IOException("SRT socket is closed")

        if (packetOffset >= packet.size) {
            packet = try {
                activeSocket.recv(TS_PAYLOAD_SIZE, MsgCtrl())
            } catch (error: Exception) {
                val detail = error.message.orEmpty()
                    .replace(Regex("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b"), "<ip>")
                    .take(240)
                record("read_failed type=${error.javaClass.simpleName} detail=$detail")
                throw IOException("SRT receive failed", error)
            }
            packetOffset = 0
            if (packet.isEmpty()) throw IOException("SRT connection returned an empty packet")
            if (!loggedFirstPacket) {
                loggedFirstPacket = true
                record("first_mpegts_packet_bytes=${packet.size}")
                Log.i(TAG, "first_mpegts_packet_bytes=${packet.size}")
            }
            sampleNetworkMetrics(activeSocket)
        }

        val count = minOf(length, packet.size - packetOffset)
        System.arraycopy(packet, packetOffset, buffer, offset, count)
        packetOffset += count
        bytesTransferred(count)
        return count
    }

    override fun getUri(): Uri? = uri

    override fun close() {
        record("source_closed")
        packet = ByteArray(0)
        packetOffset = 0
        closeSockets()
        if (opened) {
            opened = false
            transferEnded()
        }
    }

    private fun closeSockets() {
        val activeSocket = socket
        socket = null
        try {
            activeSocket?.close()
        } catch (_: Exception) {
        }
    }

    private fun sampleNetworkMetrics(activeSocket: SrtSocket) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastMetricsSampleElapsedMs < METRICS_SAMPLE_INTERVAL_MS) return
        lastMetricsSampleElapsedMs = now
        runCatching {
            val stats = activeSocket.bstats(false)
            stats.toSrtReceiveMetrics(rttVariationTracker.sample(stats.msRTT))
        }
            .onSuccess { snapshot ->
                record(snapshot.diagnosticEvent())
                runCatching { onNetworkMetrics(snapshot) }
            }
            .onFailure { error ->
                record("srt_input_stats_unavailable type=${error.javaClass.simpleName}")
            }
    }

    private fun record(event: String) {
        val file = diagnosticsFile ?: return
        synchronized(DIAGNOSTIC_LOCK) {
            runCatching {
                if (file.length() > MAX_DIAGNOSTICS_BYTES) file.writeText("")
                file.appendText("${System.currentTimeMillis()} $event\n")
            }
        }
    }

    class Factory(
        context: Context,
        private val onNetworkMetrics: (SrtLinkMetricsSnapshot) -> Unit = {},
    ) : DataSource.Factory {
        private val diagnosticsFile = if (
            context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        ) File(context.applicationContext.filesDir, "srt_diagnostics.log") else null

        override fun createDataSource(): DataSource = SrtDataSource(diagnosticsFile, onNetworkMetrics)
    }

    private companion object {
        const val TAG = "SrtDataSource"
        const val TS_PAYLOAD_SIZE = 1316
        const val MAX_DIAGNOSTICS_BYTES = 512 * 1024L
        const val METRICS_SAMPLE_INTERVAL_MS = 1_000L
        const val DEFAULT_SRT_LATENCY_MS = 30
        val DIAGNOSTIC_LOCK = Any()
    }
}
