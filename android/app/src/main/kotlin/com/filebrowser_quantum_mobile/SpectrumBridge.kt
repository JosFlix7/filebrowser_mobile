package com.filebrowser_quantum_mobile

import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.hypot

/// Forwards Android Visualizer FFT frames for the player session.
/// Failures are reported as `false` so playback can use a normal seek bar.
object SpectrumBridge : EventChannel.StreamHandler {
    private const val METHOD = "filebrowser_mobile/spectrum"
    private const val EVENTS = "filebrowser_mobile/spectrum_events"
    private val main = Handler(Looper.getMainLooper())
    private var visualizer: Visualizer? = null
    private var sink: EventChannel.EventSink? = null

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, METHOD)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val session = call.argument<Int>("sessionId")
                        if (session == null) {
                            result.success(false)
                        } else {
                            result.success(start(session))
                        }
                    }
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        EventChannel(engine.dartExecutor.binaryMessenger, EVENTS)
            .setStreamHandler(this)
    }

    private fun start(sessionId: Int): Boolean {
        stopVisualizer()
        return try {
            val range = Visualizer.getCaptureSizeRange()
            val capture = Visualizer(sessionId)
            capture.captureSize = range[1]
            capture.setDataCaptureListener(
                object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(
                        visualizer: Visualizer?,
                        waveform: ByteArray?,
                        samplingRate: Int,
                    ) {
                    }

                    override fun onFftDataCapture(
                        visualizer: Visualizer?,
                        fft: ByteArray?,
                        samplingRate: Int,
                    ) {
                        if (fft == null) return
                        val bands = bands(fft, 16)
                        main.post { sink?.success(bands) }
                    }
                },
                Visualizer.getMaxCaptureRate() / 2,
                false,
                true,
            )
            capture.enabled = true
            visualizer = capture
            true
        } catch (_: Throwable) {
            stopVisualizer()
            false
        }
    }

    private fun bands(fft: ByteArray, count: Int): List<Double> {
        val n = fft.size / 2
        if (n <= 1) return List(count) { 0.0 }
        val magnitudes = DoubleArray(n)
        magnitudes[0] = abs(fft[0].toInt()).toDouble()
        var index = 1
        while (index < n - 1) {
            val real = fft[2 * index].toDouble()
            val imaginary = fft[2 * index + 1].toDouble()
            magnitudes[index] = hypot(real, imaginary)
            index++
        }
        magnitudes[n - 1] = abs(fft[1].toInt()).toDouble()
        val out = ArrayList<Double>(count)
        val bucket = (n / count).coerceAtLeast(1)
        for (band in 0 until count) {
            val start = band * bucket
            if (start >= n) {
                out.add(0.0)
                continue
            }
            val end = minOf(n, start + bucket)
            var sum = 0.0
            for (bin in start until end) sum += magnitudes[bin]
            out.add(sum / (end - start))
        }
        return out
    }

    private fun stop() {
        stopVisualizer()
    }

    private fun stopVisualizer() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (_: Throwable) {
        }
        visualizer = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        stopVisualizer()
    }
}
