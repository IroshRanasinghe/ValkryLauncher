package lk.codezync.car_launcher

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.os.Build
import android.view.InputDevice
import android.view.KeyEvent
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * What this head unit is and how it talks to apps, for the problem report.
 * Steering wheel buttons, the car being switched on and the cameras all
 * reach Android in a way of each unit maker's own, so the report shows
 * which way this unit uses: its input devices, the keys and messages it sent
 * the launcher lately, and the cameras it shares with apps.
 */
object UnitReport {

    /**
     * Messages other head units send for wheel buttons and the car being
     * switched on or off. Only names: any of them this unit sends is noted.
     */
    val SIGNALS = listOf(
        "com.microntek.irkeyDown", "com.microntek.irkeyUp", "com.microntek.bootcheck",
        "com.fyt.boot.ACCON", "com.fyt.boot.ACCOFF",
        "com.ts.main.uiaccon", "com.ts.main.uiaccoff",
        "com.cayboy.action.ACC_ON", "com.cayboy.action.ACC_OFF",
        "autochips.intent.action.QB_POWERON", "autochips.intent.action.QB_POWEROFF",
        "autochips.intent.action.PREQB_POWEROFF",
        Intent.ACTION_MEDIA_BUTTON, "android.media.VOLUME_CHANGED_ACTION",
        Intent.ACTION_SCREEN_ON, Intent.ACTION_SCREEN_OFF, Intent.ACTION_SHUTDOWN,
    )

    /** Names that mark a unit maker's own apps and system properties. */
    private val VENDOR = Regex(
        "syu|fyt|microntek|mtc|\\bts\\.|topway|autochips|hct|nwd|tw\\.|canbus|mcu|backcar|avm|" +
            "reverse|carcam|avin|steer|wheel|keylearn|\\bacc\\b|carsetting|carservice",
        RegexOption.IGNORE_CASE,
    )

    private const val KEEP = 100
    private const val TAG = "UnitReport"
    private fun prefs(c: Context) = c.getSharedPreferences("unitReport", Context.MODE_PRIVATE)

    // ---- What arrived lately ---------------------------------------------------

    /** Notes the messages in [SIGNALS] while the launcher runs. */
    val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == "android.media.VOLUME_CHANGED_ACTION") {
                // Comes once for each kind of sound: only the music's counts.
                val music = AudioManager.STREAM_MUSIC
                if (intent.getIntExtra("android.media.EXTRA_VOLUME_STREAM_TYPE", -1) == music) {
                    note(context, "signal music volume changed")
                }
                return
            }
            val extras = intent.extras?.let { b ->
                @Suppress("DEPRECATION")
                b.keySet().sorted().joinToString(", ") { "$it=${b.get(it).toString().take(60)}" }
            }.orEmpty()
            note(context, "signal ${intent.action}${if (extras.isEmpty()) "" else " ($extras)"}")
        }
    }

    fun listen(context: Context) {
        val filter = IntentFilter().apply { SIGNALS.forEach(::addAction) }
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        else context.registerReceiver(receiver, filter)
    }

    /** A key press that reached the launcher. Letters and digits are left out: they may be typing. */
    fun key(context: Context, e: KeyEvent) {
        if (e.action != KeyEvent.ACTION_DOWN || e.repeatCount > 0 || isTyping(e.keyCode)) return
        val device = e.device?.name ?: "device ${e.deviceId}"
        note(context, "key ${KeyEvent.keyCodeToString(e.keyCode)} scan ${e.scanCode} from \"$device\"")
    }

    fun isTyping(keyCode: Int) =
        keyCode in KeyEvent.KEYCODE_0..KeyEvent.KEYCODE_9 ||
            keyCode in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z ||
            keyCode in KeyEvent.KEYCODE_NUMPAD_0..KeyEvent.KEYCODE_NUMPAD_9

    /** Gets each new line while the head unit log screen is open. Main thread. */
    var live: ((String) -> Unit)? = null

    /** Also in Android's log: `adb logcat -s UnitReport`. */
    @Synchronized
    fun note(context: Context, what: String) {
        android.util.Log.i(TAG, what)
        val p = prefs(context)
        val time = SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(Date())
        val lines = add(heard(context), time, what)
        p.edit().putString("heard", lines.joinToString("\n")).apply()
        val line = lines.last()
        main.post { live?.invoke(line) }
    }

    private val main by lazy { android.os.Handler(android.os.Looper.getMainLooper()) }

    /** Oldest first. */
    fun heard(context: Context): List<String> =
        prefs(context).getString("heard", "").orEmpty().lines().filter { it.isNotEmpty() }

    fun clear(context: Context) {
        prefs(context).edit().remove("heard").apply()
    }

    // ---- Opening each camera -----------------------------------------------------

    /**
     * Opens each camera Android lists, one after the other, and notes what
     * happened: opened, or why not (in use by the unit's own camera app,
     * turned off, no permission...). Each is closed again at once. Main thread.
     */
    fun testCameras(context: Context, done: () -> Unit) {
        val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val ids = try {
            cm.cameraIdList.toList()
        } catch (e: Exception) {
            note(context, "camera list unreadable: $e")
            return done()
        }
        note(context, "camera test: Android lists ${ids.size} camera(s)${if (ids.isEmpty()) "" else ": " + ids.joinToString()}")
        fun next(i: Int) {
            if (i >= ids.size) return done()
            val id = ids[i]
            var finished = false
            fun result(what: String) {
                if (finished) return
                finished = true
                note(context, "camera $id: $what")
                main.post { next(i + 1) }
            }
            main.postDelayed({ result("no answer in 5 s") }, 5000)
            try {
                cm.openCamera(id, object : android.hardware.camera2.CameraDevice.StateCallback() {
                    override fun onOpened(camera: android.hardware.camera2.CameraDevice) {
                        camera.close()
                        result("opened fine")
                    }
                    override fun onDisconnected(camera: android.hardware.camera2.CameraDevice) {
                        camera.close()
                        result("taken away at once (another app has it)")
                    }
                    override fun onError(camera: android.hardware.camera2.CameraDevice, error: Int) {
                        camera.close()
                        result("error ${cameraError(error)}")
                    }
                }, main)
            } catch (e: SecurityException) {
                result("no camera permission")
            } catch (e: android.hardware.camera2.CameraAccessException) {
                result("refused: ${accessReason(e.reason)}")
            } catch (e: Exception) {
                result("failed: $e")
            }
        }
        next(0)
    }

    private fun cameraError(e: Int) = when (e) {
        android.hardware.camera2.CameraDevice.StateCallback.ERROR_CAMERA_IN_USE -> "in use by another app"
        android.hardware.camera2.CameraDevice.StateCallback.ERROR_MAX_CAMERAS_IN_USE -> "too many cameras open"
        android.hardware.camera2.CameraDevice.StateCallback.ERROR_CAMERA_DISABLED -> "turned off by the unit"
        android.hardware.camera2.CameraDevice.StateCallback.ERROR_CAMERA_DEVICE -> "camera fault"
        android.hardware.camera2.CameraDevice.StateCallback.ERROR_CAMERA_SERVICE -> "camera service fault"
        else -> "$e"
    }

    private fun accessReason(r: Int) = when (r) {
        android.hardware.camera2.CameraAccessException.CAMERA_IN_USE -> "in use by another app"
        android.hardware.camera2.CameraAccessException.MAX_CAMERAS_IN_USE -> "too many cameras open"
        android.hardware.camera2.CameraAccessException.CAMERA_DISABLED -> "turned off by the unit"
        android.hardware.camera2.CameraAccessException.CAMERA_DISCONNECTED -> "not connected"
        android.hardware.camera2.CameraAccessException.CAMERA_ERROR -> "camera fault"
        else -> "$r"
    }

    /** [lines] with [what] added; the same thing again only counts up. */
    fun add(lines: List<String>, time: String, what: String): List<String> {
        val last = lines.lastOrNull()
        val same = Regex("""^\S+ \S+ (.*?)(?: ×(\d+))?$""").find(last ?: "")
        val out = if (same != null && same.groupValues[1] == what) {
            val n = (same.groupValues[2].toIntOrNull() ?: 1) + 1
            lines.dropLast(1) + "$time $what ×$n"
        } else {
            lines + "$time $what"
        }
        return out.takeLast(KEEP)
    }

    // ---- The report ------------------------------------------------------------

    /** Not on the main thread: reads system properties. */
    fun text(context: Context): String = listOf(
        "Platform: ${Build.MANUFACTURER} / ${Build.BRAND} / ${Build.MODEL} / board ${Build.BOARD} / " +
            "hardware ${Build.HARDWARE}",
        "Build: ${Build.DISPLAY}",
        section("Unit properties", properties(context)),
        section("Unit apps", vendorApps(context)),
        section("Input devices", inputDevices()),
        section("Cameras", cameras(context)),
        section("Video inputs", videoInputs()),
        section("Keys and messages heard lately", heard(context)),
    ).joinToString("\n")

    private fun section(title: String, lines: List<String>) =
        "\n$title:\n" + lines.filter { it.isNotBlank() }.ifEmpty { listOf("none") }
            .joinToString("\n") { "  $it" }

    private fun properties(context: Context) = UnitSignals(context).all()
        .filterKeys { it.startsWith("prop:") && (VENDOR.containsMatchIn(it) || it in PLATFORM_PROPS) }
        .toSortedMap().map { (k, v) -> "${k.removePrefix("prop:")}=$v" }.take(60)

    private val PLATFORM_PROPS = setOf("prop:ro.board.platform", "prop:ro.hardware", "prop:ro.product.board")

    private fun vendorApps(context: Context): List<String> = try {
        context.packageManager.getInstalledPackages(0).map { it.packageName }
            .filter { VENDOR.containsMatchIn(it) }.sorted().take(60)
    } catch (e: Exception) {
        listOf("unreadable: ${e.javaClass.simpleName}")
    }

    private val WHEEL_KEYS = mapOf(
        KeyEvent.KEYCODE_MEDIA_NEXT to "next", KeyEvent.KEYCODE_MEDIA_PREVIOUS to "previous",
        KeyEvent.KEYCODE_VOLUME_UP to "vol+", KeyEvent.KEYCODE_VOLUME_DOWN to "vol-",
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE to "play/pause", KeyEvent.KEYCODE_VOLUME_MUTE to "mute",
        KeyEvent.KEYCODE_CALL to "call", KeyEvent.KEYCODE_ENDCALL to "end call",
        KeyEvent.KEYCODE_HEADSETHOOK to "hook", KeyEvent.KEYCODE_VOICE_ASSIST to "voice",
    )

    private fun inputDevices(): List<String> =
        InputDevice.getDeviceIds().toList().mapNotNull { InputDevice.getDevice(it) }.map { d ->
            val has = d.hasKeys(*WHEEL_KEYS.keys.toIntArray())
            val keys = WHEEL_KEYS.values.filterIndexed { i, _ -> has[i] }
            "\"${d.name}\" ${"%04x:%04x".format(d.vendorId, d.productId)} " +
                "sources 0x${Integer.toHexString(d.sources)}" +
                (if (d.isVirtual) " virtual" else "") +
                (if (keys.isEmpty()) "" else " keys: ${keys.joinToString(" ")}")
        }

    private fun cameras(context: Context): List<String> = try {
        val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        cm.cameraIdList.map { id ->
            val c = cm.getCameraCharacteristics(id)
            val facing = when (c.get(CameraCharacteristics.LENS_FACING)) {
                CameraCharacteristics.LENS_FACING_BACK -> "back"
                CameraCharacteristics.LENS_FACING_FRONT -> "front"
                CameraCharacteristics.LENS_FACING_EXTERNAL -> "external"
                else -> "unknown"
            }
            val level = when (c.get(CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL)) {
                CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_LEGACY -> "legacy"
                CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED -> "limited"
                CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_FULL -> "full"
                CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_3 -> "level 3"
                CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL_EXTERNAL -> "external"
                else -> "?"
            }
            val compatible = c.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
                ?.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_BACKWARD_COMPATIBLE) == true
            "camera $id: $facing, $level, " +
                if (shownToApps(facing, compatible)) "the launcher can show it"
                else "hidden from the launcher (${if (compatible) "facing unknown" else "not a normal camera"})"
        }
    } catch (e: Exception) {
        listOf("unreadable: ${e.javaClass.simpleName}")
    }

    /** Whether the camera plugin (CameraX) lists such a camera. */
    fun shownToApps(facing: String, backwardCompatible: Boolean) =
        backwardCompatible && facing != "unknown"

    /** The unit's video capture devices, which may carry cameras Android doesn't share. */
    private fun videoInputs(): List<String> = try {
        File("/sys/class/video4linux").listFiles().orEmpty().sortedBy { it.name }.map {
            val name = try { File(it, "name").readText().trim() } catch (_: Exception) { "?" }
            "${it.name}: $name"
        }
    } catch (_: Exception) {
        emptyList()
    }
}
