package com.codingbr.snapdragonweblab.inference

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import java.io.File
import java.util.concurrent.Executors

/** Explicit, debug-only synthetic smoke/latency probe. It never opens video input. */
class DebugFaceModelProbeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION) return

        val pending = goAsync()
        executor.execute {
            try {
                val report = File(context.filesDir, REPORT_PATH)
                report.parentFile?.mkdirs()
                report.writeText("status=running\n")
                val lines = FaceModelRuntimeProbe(context.applicationContext).run()
                val complete = listOf("status=complete") + lines
                val temporary = File(report.parentFile, "${report.name}.tmp")
                temporary.writeText(complete.joinToString(separator = "\n", postfix = "\n"))
                if (!temporary.renameTo(report)) {
                    report.writeText(complete.joinToString(separator = "\n", postfix = "\n"))
                    temporary.delete()
                }
                complete.forEach { Log.i(TAG, it) }
            } catch (error: Throwable) {
                val failure = "status=failed error=${error.javaClass.simpleName}:${error.message.orEmpty()}"
                runCatching {
                    File(context.filesDir, REPORT_PATH).apply {
                        parentFile?.mkdirs()
                        writeText("$failure\n")
                    }
                }
                Log.e(TAG, failure, error)
            } finally {
                pending.finish()
            }
        }
    }

    private companion object {
        const val ACTION = "com.codingbr.snapdragonweblab.DEBUG_FACE_MODEL_PROBE"
        const val TAG = "FaceModelProbe"
        const val REPORT_PATH = "diagnostics/face_model_runtime_probe.txt"
        val executor = Executors.newSingleThreadExecutor { task ->
            Thread(task, "face-model-runtime-probe").apply { isDaemon = true }
        }
    }
}
