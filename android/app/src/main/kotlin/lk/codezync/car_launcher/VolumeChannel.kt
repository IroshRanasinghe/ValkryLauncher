package lk.codezync.car_launcher

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.os.Build
import android.view.KeyEvent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * The music volume for the launcher's own pop-up and the ring on the volume
 * button. Sends {value, max, key} whenever the level changes, key true when
 * a volume key changed it on the launcher's screen. Main thread only.
 */
class VolumeChannel(private val context: Context, messenger: BinaryMessenger) {

    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var sink: EventChannel.EventSink? = null

    /** Volume keys change the level quietly and show the launcher's pop-up. */
    private var own = false

    /** Before the volume key mute, for the key that unmutes. */
    private var beforeMute = 0

    private val changes = object : BroadcastReceiver() {
        override fun onReceive(c: Context?, i: Intent?) {
            if (i?.getIntExtra("android.media.EXTRA_VOLUME_STREAM_TYPE", -1) == AudioManager.STREAM_MUSIC) send(false)
        }
    }

    init {
        instance = this
        EventChannel(messenger, "car_launcher/volumeLevel").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
                val filter = IntentFilter("android.media.VOLUME_CHANGED_ACTION")
                if (Build.VERSION.SDK_INT >= 33) {
                    context.registerReceiver(changes, filter, Context.RECEIVER_EXPORTED)
                } else {
                    context.registerReceiver(changes, filter)
                }
                send(false)
            }

            override fun onCancel(arguments: Any?) {
                sink = null
                try {
                    context.unregisterReceiver(changes)
                } catch (e: IllegalArgumentException) {
                }
            }
        })
        MethodChannel(messenger, "car_launcher/volumeKeys").setMethodCallHandler { call, result ->
            when (call.method) {
                "own" -> {
                    own = call.argument<Boolean>("on") == true
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun send(key: Boolean) {
        sink?.success(
            mapOf(
                "value" to audio.getStreamVolume(AudioManager.STREAM_MUSIC),
                "max" to audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC),
                "key" to key,
            )
        )
    }

    /** True when a volume key was handled here, so Android shows nothing. */
    fun handle(e: KeyEvent): Boolean {
        if (!own || sink == null) return false
        // During a call, the keys set the call volume: Android's own job.
        if (audio.mode != AudioManager.MODE_NORMAL) return false
        val change = when (e.keyCode) {
            KeyEvent.KEYCODE_VOLUME_UP -> 1
            KeyEvent.KEYCODE_VOLUME_DOWN -> -1
            KeyEvent.KEYCODE_VOLUME_MUTE -> 0
            else -> return false
        }
        if (e.action != KeyEvent.ACTION_DOWN) return true
        val now = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val next = when {
            change != 0 -> (now + change).coerceIn(0, max)
            e.repeatCount > 0 -> now
            now > 0 -> {
                beforeMute = now
                0
            }
            else -> if (beforeMute > 0) beforeMute else max / 3
        }
        if (next != now) audio.setStreamVolume(AudioManager.STREAM_MUSIC, next, 0)
        send(true)
        return true
    }

    companion object {
        var instance: VolumeChannel? = null
            private set
    }
}
