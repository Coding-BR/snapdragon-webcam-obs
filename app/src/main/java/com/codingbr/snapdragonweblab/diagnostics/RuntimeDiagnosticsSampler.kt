package com.codingbr.snapdragonweblab.diagnostics

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.Debug
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

data class RuntimeDiagnosticsSnapshot(
    val appCpuPercentOfDevice: Double?,
    val processorCount: Int,
    val appPssMiB: Double?,
    val availableRamMiB: Double?,
    val totalRamMiB: Double?,
    val lowMemory: Boolean?,
    val thermalStatus: String?,
) {
    fun displayText(): String {
        val cpu = appCpuPercentOfDevice?.let { String.format(Locale.US, "%.1f", it) } ?: "--"
        val pss = appPssMiB?.let { String.format(Locale.US, "%.1f MiB", it) } ?: "--"
        val availableRam = availableRamMiB?.let { String.format(Locale.US, "%.0f", it) } ?: "--"
        val totalRam = totalRamMiB?.let { String.format(Locale.US, "%.0f", it) } ?: "--"
        val thermal = thermalStatus ?: "indisponível"
        val memoryWarning = if (lowMemory == true) " · RAM baixa" else ""
        return "CPU do app: $cpu% da capacidade em $processorCount núcleos · PSS: $pss\n" +
            "RAM disponível: $availableRam / $totalRam MiB · térmico: $thermal$memoryWarning · GPU/NPU: sem leitura\n" +
            "PSS pode omitir alocações gráficas protegidas."
    }

    fun diagnosticLine(): String =
        "runtime_resources " +
            "cpu_device_capacity_pct=${appCpuPercentOfDevice?.let { String.format(Locale.US, "%.1f", it) } ?: "na"} " +
            "processor_count=$processorCount " +
            "app_pss_mib=${appPssMiB?.let { String.format(Locale.US, "%.1f", it) } ?: "na"} " +
            "ram_available_mib=${availableRamMiB?.let { String.format(Locale.US, "%.0f", it) } ?: "na"} " +
            "ram_total_mib=${totalRamMiB?.let { String.format(Locale.US, "%.0f", it) } ?: "na"} " +
            "low_memory=${lowMemory ?: "na"} thermal=${thermalStatus ?: "unavailable"}"
}

/** Samples process/system resource indicators locally while a video session is requested. */
class RuntimeDiagnosticsSampler(
    context: Context,
    private val onSample: (RuntimeDiagnosticsSnapshot) -> Unit,
) {
    private val appContext = context.applicationContext
    private val activityManager = appContext.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
    private val powerManager = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
    private val executor = Executors.newSingleThreadScheduledExecutor { task ->
        Thread(task, "runtime-diagnostics").apply { isDaemon = true }
    }
    private var samplingTask: ScheduledFuture<*>? = null

    @Synchronized
    fun start() {
        if (samplingTask?.isDone == false) return
        var previousCpuTimeMs: Long? = null
        var previousWallTimeMs: Long? = null
        samplingTask = executor.scheduleWithFixedDelay({
            val wallTimeMs = SystemClock.elapsedRealtime()
            val cpuTimeMs = Process.getElapsedCpuTime()
            val processors = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)
            val cpuPercent = if (previousCpuTimeMs != null && previousWallTimeMs != null) {
                val wallDelta = wallTimeMs - previousWallTimeMs!!
                val cpuDelta = cpuTimeMs - previousCpuTimeMs!!
                if (wallDelta > 0L && cpuDelta >= 0L) {
                    ((cpuDelta.toDouble() / wallDelta) / processors * 100.0).coerceIn(0.0, 100.0)
                } else {
                    null
                }
            } else {
                null
            }
            previousCpuTimeMs = cpuTimeMs
            previousWallTimeMs = wallTimeMs

            val snapshot = runCatching {
                val memoryInfo = Debug.MemoryInfo()
                Debug.getMemoryInfo(memoryInfo)
                val systemMemory = activityManager?.let { manager ->
                    ActivityManager.MemoryInfo().also(manager::getMemoryInfo)
                }
                RuntimeDiagnosticsSnapshot(
                    appCpuPercentOfDevice = cpuPercent,
                    processorCount = processors,
                    appPssMiB = memoryInfo.totalPss / 1024.0,
                    availableRamMiB = systemMemory?.availMem?.div(MEBIBYTE.toDouble()),
                    totalRamMiB = systemMemory?.totalMem?.div(MEBIBYTE.toDouble()),
                    lowMemory = systemMemory?.lowMemory,
                    thermalStatus = currentThermalStatus(),
                )
            }.getOrElse {
                RuntimeDiagnosticsSnapshot(
                    appCpuPercentOfDevice = cpuPercent,
                    processorCount = processors,
                    appPssMiB = null,
                    availableRamMiB = null,
                    totalRamMiB = null,
                    lowMemory = null,
                    thermalStatus = null,
                )
            }
            runCatching { onSample(snapshot) }
        }, 0L, SAMPLE_INTERVAL_SECONDS, TimeUnit.SECONDS)
    }

    @Synchronized
    fun stop() {
        samplingTask?.cancel(false)
        samplingTask = null
    }

    @Synchronized
    fun close() {
        stop()
        executor.shutdownNow()
    }

    private fun currentThermalStatus(): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val status = powerManager?.currentThermalStatus ?: return null
        return when (status) {
            PowerManager.THERMAL_STATUS_NONE -> "normal"
            PowerManager.THERMAL_STATUS_LIGHT -> "leve"
            PowerManager.THERMAL_STATUS_MODERATE -> "moderado"
            PowerManager.THERMAL_STATUS_SEVERE -> "grave"
            PowerManager.THERMAL_STATUS_CRITICAL -> "crítico"
            PowerManager.THERMAL_STATUS_EMERGENCY -> "emergência"
            PowerManager.THERMAL_STATUS_SHUTDOWN -> "desligamento"
            else -> "desconhecido($status)"
        }
    }

    private companion object {
        const val SAMPLE_INTERVAL_SECONDS = 2L
        const val MEBIBYTE = 1024L * 1024L
    }
}
