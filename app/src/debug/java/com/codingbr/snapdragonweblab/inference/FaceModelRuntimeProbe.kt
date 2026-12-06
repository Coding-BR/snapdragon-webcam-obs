package com.codingbr.snapdragonweblab.inference

import android.content.Context
import android.os.SystemClock
import org.tensorflow.lite.DataType
import org.tensorflow.lite.Interpreter
import org.tensorflow.lite.gpu.CompatibilityList
import org.tensorflow.lite.gpu.GpuDelegate
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.Locale
import kotlin.math.ceil

/** Runs pinned models on zero tensors solely to verify runtime/operator compatibility. */
internal class FaceModelRuntimeProbe(private val context: Context) {
    fun run(): List<String> {
        val results = mutableListOf<String>()
        results += "probe=synthetic_zero_input_only"
        results += "runtime=LiteRT_Interpreter_1.4.2"

        val gpuSupported = runCatching {
            CompatibilityList().isDelegateSupportedOnThisDevice
        }.getOrElse { error ->
            results += "backend=gpu_delegate availability=error detail=${safe(error)}"
            false
        }
        results += "backend=gpu_delegate compatible=$gpuSupported"

        MODEL_SPECS.forEach { spec ->
            val modelBytes = context.assets.open(spec.assetName).use { it.readBytes() }
            val actualHash = sha256(modelBytes)
            if (!actualHash.equals(spec.sha256, ignoreCase = true)) {
                results += "model=${spec.assetName} status=hash_mismatch sha256=$actualHash"
                return@forEach
            }

            val modelBuffer = ByteBuffer.allocateDirect(modelBytes.size)
                .order(ByteOrder.nativeOrder())
                .put(modelBytes)
                .apply { rewind() }

            results += runBackend(spec, modelBuffer, actualHash, useGpu = false)
            if (gpuSupported) {
                results += runBackend(spec, modelBuffer, actualHash, useGpu = true)
            } else {
                results += "model=${spec.assetName} backend=gpu_delegate status=unsupported"
            }
        }
        return results
    }

    private fun runBackend(
        spec: ModelSpec,
        modelBuffer: ByteBuffer,
        modelHash: String,
        useGpu: Boolean,
    ): String {
        val backend = if (useGpu) "gpu_delegate" else "cpu"
        var delegate: GpuDelegate? = null
        var interpreter: Interpreter? = null
        try {
            val options = Interpreter.Options().setNumThreads(CPU_THREADS)
            if (useGpu) {
                val compatibility = CompatibilityList()
                if (!compatibility.isDelegateSupportedOnThisDevice) {
                    return "model=${spec.assetName} backend=gpu_delegate status=unsupported"
                }
                delegate = GpuDelegate(compatibility.bestOptionsForThisDevice)
                options.addDelegate(delegate)
            }

            val initStart = SystemClock.elapsedRealtimeNanos()
            modelBuffer.rewind()
            interpreter = Interpreter(modelBuffer, options)
            val initMs = elapsedMs(initStart)

            val inputTensor = interpreter.getInputTensor(0)
            val inputShape = inputTensor.shape()
            if (inputTensor.dataType() != DataType.FLOAT32 || !inputShape.contentEquals(spec.inputShape)) {
                return "model=${spec.assetName} backend=$backend status=signature_mismatch " +
                    "input_type=${inputTensor.dataType()} input_shape=${inputShape.joinToString("x")}"
            }

            val input = allocateTensor(inputTensor.numBytes())
            val outputs = linkedMapOf<Int, Any>()
            val outputShapes = (0 until interpreter.outputTensorCount).map { index ->
                val tensor = interpreter.getOutputTensor(index)
                outputs[index] = allocateTensor(tensor.numBytes())
                tensor.shape().joinToString("x")
            }

            repeat(WARMUP_RUNS) { invoke(interpreter, input, outputs) }
            val timings = LongArray(MEASURED_RUNS) {
                val start = SystemClock.elapsedRealtimeNanos()
                invoke(interpreter, input, outputs)
                SystemClock.elapsedRealtimeNanos() - start
            }.map { it / 1_000_000.0 }.sorted()

            return "model=${spec.assetName} backend=$backend status=ok sha256=$modelHash " +
                "input=${inputShape.joinToString("x")} outputs=${outputShapes.joinToString(";")} " +
                "init_ms=${format(initMs)} infer_p50_ms=${format(percentile(timings, 0.50))} " +
                "infer_p95_ms=${format(percentile(timings, 0.95))} runs=$MEASURED_RUNS cpu_threads=$CPU_THREADS"
        } catch (error: Throwable) {
            return "model=${spec.assetName} backend=$backend status=error error=${safe(error)}"
        } finally {
            runCatching { interpreter?.close() }
            runCatching { delegate?.close() }
        }
    }

    private fun invoke(interpreter: Interpreter, input: ByteBuffer, outputs: Map<Int, Any>) {
        input.clear()
        outputs.values.forEach { (it as ByteBuffer).clear() }
        interpreter.runForMultipleInputsOutputs(arrayOf(input), outputs)
    }

    private fun allocateTensor(bytes: Int): ByteBuffer =
        ByteBuffer.allocateDirect(bytes).order(ByteOrder.nativeOrder())

    private fun sha256(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256")
        .digest(bytes)
        .joinToString(separator = "") { "%02x".format(it) }

    private fun elapsedMs(startNs: Long): Double =
        (SystemClock.elapsedRealtimeNanos() - startNs) / 1_000_000.0

    private fun percentile(sorted: List<Double>, fraction: Double): Double =
        sorted[(ceil(sorted.size * fraction).toInt() - 1).coerceIn(0, sorted.lastIndex)]

    private fun format(value: Double): String = String.format(Locale.US, "%.2f", value)

    private fun safe(error: Throwable): String =
        "${error.javaClass.simpleName}:${error.message.orEmpty()}"
            .replace(Regex("\\s+"), "_")
            .take(180)

    private data class ModelSpec(
        val assetName: String,
        val sha256: String,
        val inputShape: IntArray,
    )

    private companion object {
        const val CPU_THREADS = 4
        const val WARMUP_RUNS = 1
        const val MEASURED_RUNS = 5
        val MODEL_SPECS = listOf(
            ModelSpec(
                "face_detector.tflite",
                "b4578f35940bf5a1a655214a1cce5cab13eba73c1297cd78e1a04c2380b0152f",
                intArrayOf(1, 128, 128, 3),
            ),
            ModelSpec(
                "face_landmarks_detector.tflite",
                "c7d54204ce0448474c7f3fa9af494787c0965cbdd6f20fc72867e43046bd43d5",
                intArrayOf(1, 256, 256, 3),
            ),
            ModelSpec(
                "face_blendshapes.tflite",
                "4f36dded049db18d76048567439b2a7f58f1daabc00d78bfe8f3ad396a2d2082",
                intArrayOf(1, 146, 2),
            ),
        )
    }
}
