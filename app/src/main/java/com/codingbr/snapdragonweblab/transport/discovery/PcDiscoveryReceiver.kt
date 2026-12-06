package com.codingbr.snapdragonweblab.transport.discovery

import android.content.Context
import android.net.ConnectivityManager
import android.net.wifi.WifiManager
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.Closeable
import java.net.DatagramPacket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.net.SocketTimeoutException

data class DiscoveredPc(
    val address: String,
    val srtPort: Int,
    val latencyMs: Int,
    val width: Int,
    val height: Int,
    val fps: Int,
)

/** Receives the project's LAN presence beacon; it does not open an SRT connection. */
class PcDiscoveryReceiver(
    context: Context,
    private val onDevicesChanged: (List<DiscoveredPc>) -> Unit,
    private val onFailure: (String) -> Unit,
) : Closeable {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    @Volatile private var receiverJob: Job? = null
    @Volatile private var activeSocket: MulticastSocket? = null

    fun start() {
        if (receiverJob?.isActive == true) return
        receiverJob = scope.launch { receiveAnnouncements() }
    }

    fun stop() {
        receiverJob?.cancel()
        activeSocket?.close()
        activeSocket = null
    }

    override fun close() {
        stop()
        scope.cancel()
    }

    private suspend fun receiveAnnouncements() {
        val peers = linkedMapOf<String, SeenPc>()
        var lastPublished = emptyList<DiscoveredPc>()
        var multicastLock: WifiManager.MulticastLock? = null
        var socket: MulticastSocket? = null
        var multicastInterface: NetworkInterface? = null
        try {
            val wifi = appContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            multicastLock = wifi.createMulticastLock("snapdragon-webcam-pc-discovery").apply {
                setReferenceCounted(false)
                acquire()
            }
            val connectivity = appContext.getSystemService(ConnectivityManager::class.java)
                ?: throw IllegalStateException("ConnectivityManager unavailable")
            val activeNetwork = connectivity.activeNetwork
                ?: throw IllegalStateException("No active network for local discovery")
            val interfaceName = connectivity.getLinkProperties(activeNetwork)?.interfaceName
                ?: throw IllegalStateException("Active network has no interface for local discovery")
            val selectedInterface = NetworkInterface.getByName(interfaceName)
                ?: throw IllegalStateException("Active network interface is unavailable")
            multicastInterface = selectedInterface
            if (!selectedInterface.isUp) {
                throw IllegalStateException("Active network interface is down")
            }
            val group = InetAddress.getByName(MULTICAST_GROUP)
            socket = MulticastSocket(null).apply {
                reuseAddress = true
                soTimeout = RECEIVE_TIMEOUT_MS
                setNetworkInterface(selectedInterface)
                bind(InetSocketAddress(MULTICAST_PORT))
                @Suppress("DEPRECATION")
                joinGroup(InetSocketAddress(group, MULTICAST_PORT), selectedInterface)
            }
            activeSocket = socket
            Log.i(TAG, "pc_discovery_listening group=$MULTICAST_GROUP port=$MULTICAST_PORT interface=${selectedInterface.name}")

            var firstDatagramLogged = false
            while (currentCoroutineContext().isActive) {
                try {
                    val bytes = ByteArray(MAX_PACKET_BYTES)
                    val packet = DatagramPacket(bytes, bytes.size)
                    socket.receive(packet)
                    if (!firstDatagramLogged) {
                        firstDatagramLogged = true
                        Log.i(TAG, "pc_discovery_datagram_received bytes=${packet.length}")
                    }
                    parseAnnouncement(packet)?.let { device ->
                        val key = "${device.address}:${device.srtPort}"
                        val previous = peers[key]
                        peers[key] = SeenPc(device, android.os.SystemClock.elapsedRealtime())
                        if (previous == null || previous.device != device) {
                            Log.i(TAG, "pc_discovery_found address=${device.address} port=${device.srtPort}")
                        }
                    }
                } catch (_: SocketTimeoutException) {
                    // Periodic timeout also expires peers whose beacons stopped.
                }

                val now = android.os.SystemClock.elapsedRealtime()
                val removed = peers.entries.removeAll { now - it.value.lastSeenMs > PEER_TIMEOUT_MS }
                val current = peers.values.map { it.device }.sortedWith(
                    compareBy<DiscoveredPc>({ it.address }, { it.srtPort }),
                )
                if (removed || current != lastPublished) {
                    lastPublished = current
                    withContext(Dispatchers.Main) { onDevicesChanged(current) }
                }
            }
        } catch (error: Exception) {
            if (receiverJob?.isActive == true) {
                Log.w(TAG, "pc_discovery_unavailable", error)
                withContext(Dispatchers.Main) {
                    onFailure(error.message ?: error.javaClass.simpleName)
                }
            }
        } finally {
            runCatching {
                val group = InetAddress.getByName(MULTICAST_GROUP)
                val joinedInterface = multicastInterface
                if (joinedInterface != null) {
                    socket?.leaveGroup(InetSocketAddress(group, MULTICAST_PORT), joinedInterface)
                }
            }
            socket?.close()
            if (activeSocket === socket) activeSocket = null
            multicastLock?.let { lock -> if (lock.isHeld) lock.release() }
        }
    }

    private fun parseAnnouncement(packet: DatagramPacket): DiscoveredPc? = runCatching {
        val sender = packet.address as? Inet4Address ?: return null
        if (!sender.isPrivateAddress()) return null
        val json = JSONObject(String(packet.data, packet.offset, packet.length, Charsets.UTF_8))
        if (json.optString("service") != SERVICE_NAME || json.optInt("version") != PROTOCOL_VERSION ||
            json.optString("role") != ROLE_PC
        ) return null

        val port = json.optInt("srt_port", -1)
        val latency = json.optInt("latency_ms", -1)
        val width = json.optInt("width", -1)
        val height = json.optInt("height", -1)
        val fps = json.optInt("fps", -1)
        if (port !in 1..65535 || latency !in 1..5000 || width !in 160..3840 ||
            height !in 120..2160 || fps !in 1..60
        ) return null

        DiscoveredPc(sender.hostAddress ?: return null, port, latency, width, height, fps)
    }.getOrNull()

    private fun Inet4Address.isPrivateAddress(): Boolean {
        val octets = address.map { it.toInt() and 0xff }
        return octets[0] == 10 || octets[0] == 192 && octets[1] == 168 ||
            octets[0] == 172 && octets[1] in 16..31
    }

    private data class SeenPc(val device: DiscoveredPc, val lastSeenMs: Long)

    private companion object {
        const val TAG = "SnapdragonDiscovery"
        const val SERVICE_NAME = "snapdragon-webcam-lab"
        const val ROLE_PC = "pc"
        const val PROTOCOL_VERSION = 1
        const val MULTICAST_GROUP = "239.255.42.99"
        const val MULTICAST_PORT = 39710
        const val MAX_PACKET_BYTES = 1024
        const val RECEIVE_TIMEOUT_MS = 1_000
        const val PEER_TIMEOUT_MS = 5_000L
    }
}
