package lk.codezync.car_launcher

import android.accessibilityservice.AccessibilityService
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Decides which key presses belong to the launcher. Everything the driver
 * didn't give an action goes on to Android untouched. Main thread only.
 */
object WheelKeys {
    private var sink: EventChannel.EventSink? = null
    private var mapped: Set<String> = emptySet()
    private var learning = false

    /** Keys whose "down" we kept, so their "up" is kept as well. */
    private val held = mutableSetOf<String>()

    fun attach(context: Context, messenger: BinaryMessenger) {
        EventChannel(messenger, "car_launcher/wheelKeys").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
            }

            override fun onCancel(arguments: Any?) = detach()
        })
        MethodChannel(messenger, "car_launcher/wheel").setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeys" -> {
                    mapped = call.argument<List<String>>("ids").orEmpty().toSet()
                    result.success(null)
                }
                "learn" -> {
                    learning = call.argument<Boolean>("on") == true
                    result.success(null)
                }
                "enabled" -> result.success(isEnabled(context))
                "openSettings" -> result.success(
                    try {
                        context.startActivity(
                            Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        true
                    } catch (e: ActivityNotFoundException) {
                        false
                    }
                )
                else -> result.notImplemented()
            }
        }
    }

    /** The launcher is gone: pass every key on. */
    fun detach() {
        sink = null
        learning = false
        held.clear()
    }

    fun stopLearning() {
        learning = false
    }

    private fun isEnabled(context: Context): Boolean {
        val on = Settings.Secure.getString(
            context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val own = ComponentName(context, WheelKeyService::class.java)
        return on.split(':').any { ComponentName.unflattenFromString(it) == own }
    }

    /** True when the press is ours and nobody else should see it. */
    fun handle(e: KeyEvent): Boolean {
        val out = sink ?: return false
        val id = if (e.keyCode != KeyEvent.KEYCODE_UNKNOWN) "k${e.keyCode}" else "s${e.scanCode}"
        when (e.action) {
            KeyEvent.ACTION_DOWN -> {
                if (e.repeatCount > 0) return id in held
                if (!learning && id !in mapped) return false
                held += id
            }
            KeyEvent.ACTION_UP -> if (!held.remove(id)) return false
            else -> return false
        }
        out.success(
            mapOf(
                "id" to id,
                "keyCode" to e.keyCode,
                "scanCode" to e.scanCode,
                "down" to (e.action == KeyEvent.ACTION_DOWN),
            )
        )
        return true
    }
}

/**
 * Receives key presses while any app is open. Without it, the buttons still
 * work on the launcher's own screens (MainActivity.dispatchKeyEvent).
 *
 * It also notes which app is in front (its name only, never what it shows),
 * so Back on a playing YouTube video can go home instead of closing YouTube
 * and losing the video (see VideoResume).
 */
class WheelKeyService : AccessibilityService() {

    companion object {
        var connected = false
            private set
    }

    override fun onServiceConnected() {
        connected = true
    }

    /** The app in front, by package name. */
    private var foreground: String? = null

    /** The Back press being turned into Home. */
    private var backHome = false

    override fun onKeyEvent(event: KeyEvent): Boolean {
        UnitReport.key(this, event)
        return WheelKeys.handle(event) || youtubeBack(event)
    }

    /** Back on a playing YouTube video: home, leaving YouTube and its video open. */
    private fun youtubeBack(e: KeyEvent): Boolean {
        if (e.keyCode != KeyEvent.KEYCODE_BACK) return false
        return when (e.action) {
            KeyEvent.ACTION_DOWN -> {
                if (e.repeatCount == 0) {
                    backHome = VideoResume.backGoesHome(
                        foreground, VideoResume.youtube(VideoResume.sessions(this)),
                    )
                }
                backHome
            }
            KeyEvent.ACTION_UP -> {
                if (!backHome) return false
                backHome = false
                VideoResume.sentHome = true
                performGlobalAction(GLOBAL_ACTION_HOME)
                true
            }
            else -> backHome
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // A whole screen: not a dialog, a menu or a picture-in-picture window.
        if (event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && event.isFullScreen) {
            event.packageName?.let { foreground = it.toString() }
        }
    }

    override fun onInterrupt() {}

    override fun onUnbind(intent: Intent?): Boolean {
        connected = false
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        connected = false
        super.onDestroy()
    }
}
