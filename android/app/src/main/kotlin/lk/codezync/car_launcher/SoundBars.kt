package lk.codezync.car_launcher

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import kotlin.math.hypot
import kotlin.math.log10
import kotlin.math.pow

/**
 * Event channel "car_launcher/visualizer": loudness of [BANDS] pitches, low
 * to high, each 0..1, about 20 times a second while music plays.
 */
class SoundBars(private val context: Context) : EventChannel.StreamHandler {
    private companion object {
        const val BANDS = 24
        const val LOW = 50.0
        const val HIGH = 14000.0
    }

    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var vis: Visualizer? = null
    private var session = -1

    /** After Android refused, when to ask again. */
    private var again = 0L

    /** The own player and the other apps have different sessions: follow them. */
    private val follow = object : Runnable {
        override fun run() {
            attach()
            main.postDelayed(this, 1000)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        main.removeCallbacks(follow)
        follow.run()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        main.removeCallbacks(follow)
        release()
    }

    private fun release() {
        try { vis?.release() } catch (_: Throwable) {}
        vis = null
        session = -1
    }

    private fun attach() {
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) return
        // The own player's sound when it plays, otherwise everything.
        val want = MusicService.instance?.soundSession ?: 0
        if (want == session && (vis != null || SystemClock.elapsedRealtime() < again)) return
        release()
        session = want
        try {
            vis = Visualizer(want)
            vis?.apply {
                enabled = false
                captureSize = Visualizer.getCaptureSizeRange()[1].coerceAtMost(1024)
                setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(v: Visualizer, data: ByteArray, rate: Int) {}
                    override fun onFftDataCapture(v: Visualizer, data: ByteArray, rate: Int) {
                        val bars = bands(data, rate / 1000.0)
                        main.post { sink?.success(bars) }
                    }
                }, Visualizer.getMaxCaptureRate().coerceAtMost(20000), false, true)
                enabled = true
            }
        } catch (_: Throwable) {
            // Not offered by this unit, or no memory for effects right now.
            release()
            session = want
            again = SystemClock.elapsedRealtime() + 5000
        }
    }

    private fun bands(fft: ByteArray, sampleRate: Double): DoubleArray {
        val bins = fft.size / 2
        val hzPerBin = sampleRate / fft.size
        return DoubleArray(BANDS) { b ->
            val from = LOW * (HIGH / LOW).pow(b / BANDS.toDouble())
            val to = LOW * (HIGH / LOW).pow((b + 1) / BANDS.toDouble())
            val first = (from / hzPerBin).toInt().coerceIn(1, bins - 1)
            val last = (to / hzPerBin).toInt().coerceIn(first, bins - 1)
            var top = 0.0
            for (i in first..last) {
                top = maxOf(top, hypot(fft[2 * i].toDouble(), fft[2 * i + 1].toDouble()))
            }
            // 1..181 on a loudness scale
            (20 * log10(top.coerceAtLeast(1.0)) / 42).coerceIn(0.0, 1.0)
        }
    }
}
