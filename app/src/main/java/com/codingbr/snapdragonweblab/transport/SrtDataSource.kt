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
import android.util.Log
import androidx.media3.common.C
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DataSource
import io.github.thibaultbee.srtdroid.core.enums.Transtype
import io.github.thibaultbee.srtdroid.core.extensions.bind
import io.github.thibaultbee.srtdroid.core.extensions.connect
import io.github.thibaultbee.srtdroid.core.models.MsgCtrl
import io.github.thibaultbee.srtdroid.core.models.SrtSocket
import io.github.thibaultbee.srtdroid.core.models.SrtUrl
import java.io.File
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress

/** Reads MPEG-TS packets from a live SRT caller or single-client listener. */
class SrtDataSource(private val diagnosticsFile: File?) : BaseDataSource(true) {
    private var socket: SrtSocket? = null
    private var listenerSocket: SrtSocket? = null
    private var uri: Uri? = null
    private var packet = ByteArray(0)
    private var packetOffset = 0
    private var opened = false
    private var loggedFirstPacket = false

    override fun open(dataSpec: DataSpec): Long {
        transferInitializing(dataSpec)
        var stage = "parse_url"
        try {
            val parsedUrl = SrtUrl(dataSpec.uri)
            require(parsedUrl.transtype == null || parsedUrl.transtype == Transtype.LIVE) {
                "Only live SRT mode is supported"
            }
            val srtUrl = parsedUrl.copy(transtype = Transtype.LIVE, enableMessageApi = true)
            require(srtUrl.payloadSize == null || srtUrl.payloadSize == TS_PAYLOAD_SIZE) {
                "SRT MPEG-TS payload size must be $TS_PAYLOAD_SIZE bytes"
            }
            require(srtUrl.mode == null || srtUrl.mode in setOf(SrtUrl.Mode.CALLER, SrtUrl.Mode.LISTENER)) {
                "Only SRT caller and listener modes are supported"
            }

            val mode = srtUrl.mode ?: SrtUrl.Mode.CALLER
            record("open_begin mode=${mode.value} port=${srtUrl.port} type=live message_api=true latency_ms=${srtUrl.latencyInMs ?: "default"} payload_size=${srtUrl.payloadSize ?: "default"}")
            Log.i(
                TAG,
                "open_begin mode=${mode.value} port=${srtUrl.port} latency_ms=${srtUrl.latencyInMs ?: "default"} payload_size=${srtUrl.payloadSize ?: "default"}"
            )
            when (mode) {
                SrtUrl.Mode.CALLER -> {
                    stage = "caller_connect"
                    socket = SrtSocket().apply { connect(srtUrl) }
                    record("caller_connected")
                    Log.i(TAG, "caller_connected")
                }
                SrtUrl.Mode.LISTENER -> {
                    stage = "listener_bind"
                    val server = SrtSocket()
                    listenerSocket = server
                    server.serverListener = object : SrtSocket.ServerListener {
                        override fun onListen(
                            ns: SrtSocket,
                            hsVersion: Int,
                            peerAddress: InetSocketAddress,
                            streamId: String
                        ): Int {
                            if (!isLocalPeer(peerAddress.address)) {
                                record("listener_rejected_nonlocal_peer")
                                return -1
                            }
                            record("listener_handshake_received version=$hsVersion")
                            return 0
                        }
                    }
                    // srtdroid's server example binds to 0.0.0.0; accept only local peers in onListen above.
                    server.bind(srtUrl.copy(hostname = "0.0.0.0"))
                    record("listener_bound wildcard port=${srtUrl.port}")
                    Log.i(TAG, "listener_bound wildcard port=${srtUrl.port}")
                    stage = "listener_listen"
                    server.listen(1)
                    record("listener_waiting port=${srtUrl.port}")
                    Log.i(TAG, "listener_waiting port=${srtUrl.port}")
                    stage = "listener_accept"
                    socket = server.accept().first
                    record("listener_accepted")
                    Log.i(TAG, "listener_accepted")
                }
                SrtUrl.Mode.RENDEZ_VOUS -> error("Rendezvous mode is not supported")
            }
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
        val activeListener = listenerSocket
        socket = null
        listenerSocket = null
        try {
            activeSocket?.close()
        } catch (_: Exception) {
        }
        try {
            activeListener?.close()
        } catch (_: Exception) {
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

    private fun isLocalPeer(address: InetAddress): Boolean {
        if (address.isLoopbackAddress || address.isLinkLocalAddress || address.isSiteLocalAddress) return true
        val bytes = address.address
        return bytes.size == 16 && (bytes[0].toInt() and 0xfe) == 0xfc
    }

    class Factory(context: Context) : DataSource.Factory {
        private val diagnosticsFile = if (
            context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        ) File(context.applicationContext.filesDir, "srt_diagnostics.log") else null

        override fun createDataSource(): DataSource = SrtDataSource(diagnosticsFile)
    }

    private companion object {
        const val TAG = "SrtDataSource"
        const val TS_PAYLOAD_SIZE = 1316
        const val MAX_DIAGNOSTICS_BYTES = 64 * 1024L
        val DIAGNOSTIC_LOCK = Any()
    }
}
