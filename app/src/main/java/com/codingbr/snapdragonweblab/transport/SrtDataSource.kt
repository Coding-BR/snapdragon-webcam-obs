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

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DataSource
import io.github.thibaultbee.srtdroid.core.enums.Transtype
import io.github.thibaultbee.srtdroid.core.extensions.connect
import io.github.thibaultbee.srtdroid.core.models.SrtSocket
import io.github.thibaultbee.srtdroid.core.models.SrtUrl
import java.io.IOException

/** Reads MPEG-TS packets from a live SRT caller connection. */
class SrtDataSource : BaseDataSource(true) {
    private var socket: SrtSocket? = null
    private var uri: Uri? = null
    private var packet = ByteArray(0)
    private var packetOffset = 0
    private var opened = false

    override fun open(dataSpec: DataSpec): Long {
        transferInitializing(dataSpec)
        try {
            val srtUrl = SrtUrl(dataSpec.uri)
            require(srtUrl.transtype == null || srtUrl.transtype == Transtype.LIVE) {
                "Only live SRT mode is supported"
            }
            require(srtUrl.payloadSize == null || srtUrl.payloadSize == TS_PAYLOAD_SIZE) {
                "SRT MPEG-TS payload size must be $TS_PAYLOAD_SIZE bytes"
            }
            require(srtUrl.mode == null || srtUrl.mode == SrtUrl.Mode.CALLER) {
                "The Android receiver connects as an SRT caller"
            }

            socket = SrtSocket().apply { connect(srtUrl) }
            uri = Uri.parse(srtUrl.srtUri.toString())
            opened = true
            transferStarted(dataSpec)
            return C.LENGTH_UNSET.toLong()
        } catch (error: Exception) {
            socket?.close()
            socket = null
            throw IOException("Could not open SRT stream", error)
        }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        val activeSocket = socket ?: throw IOException("SRT socket is closed")

        if (packetOffset >= packet.size) {
            packet = try {
                activeSocket.recv(TS_PAYLOAD_SIZE)
            } catch (error: Exception) {
                throw IOException("SRT receive failed", error)
            }
            packetOffset = 0
            if (packet.isEmpty()) throw IOException("SRT connection returned an empty packet")
        }

        val count = minOf(length, packet.size - packetOffset)
        System.arraycopy(packet, packetOffset, buffer, offset, count)
        packetOffset += count
        bytesTransferred(count)
        return count
    }

    override fun getUri(): Uri? = uri

    override fun close() {
        val activeSocket = socket
        socket = null
        packet = ByteArray(0)
        packetOffset = 0
        try {
            activeSocket?.close()
        } finally {
            if (opened) {
                opened = false
                transferEnded()
            }
        }
    }

    class Factory : DataSource.Factory {
        override fun createDataSource(): DataSource = SrtDataSource()
    }

    private companion object {
        const val TS_PAYLOAD_SIZE = 1316
    }
}
