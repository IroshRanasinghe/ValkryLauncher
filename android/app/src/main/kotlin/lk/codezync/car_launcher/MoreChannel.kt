package lk.codezync.car_launcher

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.NotificationManager
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.CallLog
import android.provider.ContactsContract
import android.provider.Settings
import android.speech.RecognizerIntent
import android.telephony.TelephonyManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Method channel "car_launcher/more": voice commands, quick settings,
 * phone (contacts, recent calls, calling, answering) and handing places
 * to the navigation app.
 */
class MoreChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val extra: ExtraChannel,
) {
    private val io = Executors.newSingleThreadExecutor()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    val channel = MethodChannel(messenger, "car_launcher/more")

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("failed", e.message, null)
            }
        }
    }

    private fun granted(p: String) =
        activity.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun open(intent: Intent): Boolean = try {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (_: Exception) {
        false
    }

    private val audio get() = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager
    private var focus: android.media.AudioFocusRequest? = null

    /** Lower ("duck") or pause other apps' audio while the camera shows. */
    private fun holdAudio(mode: String) {
        releaseAudio()
        val gain = if (mode == "pause") AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        else AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        if (Build.VERSION.SDK_INT >= 26) {
            val req = android.media.AudioFocusRequest.Builder(gain)
                .setAudioAttributes(
                    android.media.AudioAttributes.Builder()
                        .setUsage(android.media.AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                .setOnAudioFocusChangeListener { }
                .build()
            audio.requestAudioFocus(req)
            focus = req
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(null, AudioManager.STREAM_MUSIC, gain)
        }
    }

    private fun releaseAudio() {
        if (Build.VERSION.SDK_INT >= 26) {
            focus?.let { audio.abandonAudioFocusRequest(it) }
            focus = null
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(null)
        }
    }

    private val notifications get() = activity.getSystemService(NotificationManager::class.java)

    @SuppressLint("MissingPermission")
    /** Mobile signal from 0 to 4, or -1 when there is no SIM card or it can't be read. */
    private fun mobileSignal(): Int {
        if (Build.VERSION.SDK_INT < 28) return -1
        return try {
            val tm = activity.getSystemService(TelephonyManager::class.java)
            if (tm?.simState != TelephonyManager.SIM_STATE_READY) -1 else tm.signalStrength?.level ?: -1
        } catch (_: Exception) {
            -1
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "holdAudio" -> {
                holdAudio(call.argument<String>("mode") ?: "duck")
                result.success(true)
            }
            "releaseAudio" -> {
                releaseAudio()
                result.success(true)
            }
            // ---- Voice ------------------------------------------------------
            "listen" -> {
                val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_PROMPT, "Say a command")
                    .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
                if (i.resolveActivity(activity.packageManager) == null) {
                    return result.error("unavailable", "No speech recogniser on this device", null)
                }
                extra.startForResult(i) { code, data ->
                    val list = if (code == Activity.RESULT_OK)
                        data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS) else null
                    result.success(list ?: emptyList<String>())
                }
            }

            // ---- Quick settings ---------------------------------------------
            "quickState" -> {
                val wifi = activity.applicationContext.getSystemService(WifiManager::class.java)
                val bt = BluetoothAdapter.getDefaultAdapter()
                val nm = notifications
                result.success(
                    mapOf(
                        "wifi" to (wifi?.isWifiEnabled ?: false),
                        "bluetooth" to (bt?.isEnabled ?: false),
                        "hasBluetooth" to (bt != null),
                        "signal" to mobileSignal(),
                        "dnd" to (nm.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL),
                        "dndAccess" to nm.isNotificationPolicyAccessGranted,
                        "volume" to audio.getStreamVolume(AudioManager.STREAM_MUSIC),
                        "maxVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC),
                        "brightness" to try {
                            Settings.System.getInt(activity.contentResolver, Settings.System.SCREEN_BRIGHTNESS)
                        } catch (_: Exception) { 128 },
                        "canWrite" to Settings.System.canWrite(activity),
                    )
                )
            }
            "toggleWifi" -> {
                // Apps can switch Wi-Fi directly only up to Android 9.
                val wifi = activity.applicationContext.getSystemService(WifiManager::class.java)
                if (Build.VERSION.SDK_INT < 29 && wifi != null) {
                    @Suppress("DEPRECATION")
                    wifi.isWifiEnabled = !wifi.isWifiEnabled
                    result.success(true)
                } else {
                    open(Intent(Settings.Panel.ACTION_WIFI))
                    result.success(false)
                }
            }
            "toggleBluetooth" -> {
                val bt = BluetoothAdapter.getDefaultAdapter()
                val canSwitch = Build.VERSION.SDK_INT < 33 && bt != null &&
                    (Build.VERSION.SDK_INT < 31 || granted(Manifest.permission.BLUETOOTH_CONNECT))
                if (canSwitch) {
                    @Suppress("DEPRECATION")
                    if (bt!!.isEnabled) bt.disable() else bt.enable()
                    result.success(true)
                } else {
                    open(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(false)
                }
            }
            "openHotspot" -> {
                val tether = Intent().setClassName("com.android.settings", "com.android.settings.TetherSettings")
                if (!open(tether)) open(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                result.success(true)
            }
            "openInternet" -> {
                if (Build.VERSION.SDK_INT >= 29) open(Intent(Settings.Panel.ACTION_INTERNET_CONNECTIVITY))
                else open(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                result.success(true)
            }
            "setDnd" -> {
                val nm = notifications
                if (!nm.isNotificationPolicyAccessGranted) {
                    open(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                    return result.success(false)
                }
                nm.setInterruptionFilter(
                    if (call.argument<Boolean>("on") == true) NotificationManager.INTERRUPTION_FILTER_PRIORITY
                    else NotificationManager.INTERRUPTION_FILTER_ALL
                )
                result.success(true)
            }

            // ---- Phone ------------------------------------------------------
            "contacts" -> extra.requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS)) {
                if (!granted(Manifest.permission.READ_CONTACTS)) return@requestPermissions result.success(null)
                io.execute {
                    val out = ArrayList<Map<String, Any?>>()
                    val seen = HashSet<String>()
                    activity.contentResolver.query(
                        ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                        arrayOf(
                            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                            ContactsContract.CommonDataKinds.Phone.NUMBER,
                            ContactsContract.CommonDataKinds.Phone.STARRED,
                        ),
                        null, null,
                        ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " COLLATE NOCASE",
                    )?.use { c ->
                        while (c.moveToNext()) {
                            val name = c.getString(0) ?: continue
                            val number = c.getString(1) ?: continue
                            val key = name + "|" + number.filter { it.isDigit() }.takeLast(9)
                            if (!seen.add(key)) continue
                            out.add(mapOf("name" to name, "number" to number, "starred" to (c.getInt(2) == 1)))
                        }
                    }
                    main.post { result.success(out) }
                }
            }
            "callLog" -> extra.requestPermissions(arrayOf(Manifest.permission.READ_CALL_LOG)) {
                if (!granted(Manifest.permission.READ_CALL_LOG)) return@requestPermissions result.success(null)
                io.execute {
                    val out = ArrayList<Map<String, Any?>>()
                    activity.contentResolver.query(
                        CallLog.Calls.CONTENT_URI,
                        arrayOf(CallLog.Calls.CACHED_NAME, CallLog.Calls.NUMBER, CallLog.Calls.TYPE, CallLog.Calls.DATE),
                        null, null, CallLog.Calls.DATE + " DESC",
                    )?.use { c ->
                        while (c.moveToNext() && out.size < 40) {
                            out.add(
                                mapOf(
                                    "name" to c.getString(0),
                                    "number" to (c.getString(1) ?: ""),
                                    "type" to c.getInt(2),
                                    "date" to c.getLong(3),
                                )
                            )
                        }
                    }
                    main.post { result.success(out) }
                }
            }
            "call" -> {
                val number = call.argument<String>("number")!!
                extra.requestPermissions(arrayOf(Manifest.permission.CALL_PHONE)) {
                    val uri = Uri.fromParts("tel", number, null)
                    val ok = if (granted(Manifest.permission.CALL_PHONE)) open(Intent(Intent.ACTION_CALL, uri))
                    else open(Intent(Intent.ACTION_DIAL, uri))
                    result.success(ok)
                }
            }
            "callAction" -> {
                val a = MediaListenerService.callActions[call.argument<String>("key")]
                    ?.getOrNull(call.argument<Int>("index") ?: -1)
                result.success(
                    try { a?.actionIntent?.send(); a != null } catch (_: Exception) { false }
                )
            }
            "openCall" -> {
                val pi = MediaListenerService.callIntents[call.argument<String>("key")]
                result.success(try { pi?.send(); pi != null } catch (_: Exception) { false })
            }

            // ---- Places -----------------------------------------------------
            "navigate" -> {
                val q = call.argument<String>("query")!!
                val pkg = call.argument<String>("package")
                val enc = Uri.encode(q)
                // Waze takes an exact "lat,lng" separately from a search.
                val waze = if (Regex("-?[0-9.]+,-?[0-9.]+").matches(q)) "ll" else "q"
                val tries = buildList {
                    when (pkg) {
                        "com.waze" -> add(Intent(Intent.ACTION_VIEW, Uri.parse("https://waze.com/ul?$waze=$enc&navigate=yes")).setPackage(pkg))
                        "com.google.android.apps.maps" -> add(Intent(Intent.ACTION_VIEW, Uri.parse("google.navigation:q=$enc")).setPackage(pkg))
                        null -> {}
                        else -> add(Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q=$enc")).setPackage(pkg))
                    }
                    add(Intent(Intent.ACTION_VIEW, Uri.parse("google.navigation:q=$enc")))
                    add(Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q=$enc")))
                }
                result.success(tries.any { open(it) })
            }
            "showPlace" -> {
                val lat = call.argument<Double>("lat")!!
                val lng = call.argument<Double>("lng")!!
                val label = Uri.encode(call.argument<String>("label") ?: "Place")
                val pkg = call.argument<String>("package")
                val uri = Uri.parse("geo:$lat,$lng?q=$lat,$lng($label)")
                val ok = (pkg != null && open(Intent(Intent.ACTION_VIEW, uri).setPackage(pkg))) ||
                    open(Intent(Intent.ACTION_VIEW, uri)) ||
                    open(Intent(Intent.ACTION_VIEW, Uri.parse("https://maps.google.com/?q=$lat,$lng")))
                result.success(ok)
            }
            // ---- Licence ----------------------------------------------------
            // Differs per unit and per signing key, so a debug copy has
            // another code than the released one.
            "unitId" -> {
                @SuppressLint("HardwareIds")
                val id = Settings.Secure.getString(activity.contentResolver, Settings.Secure.ANDROID_ID)
                result.success(id)
            }
            "share" -> {
                val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                    .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                result.success(open(Intent.createChooser(send, "Share")))
            }
            else -> result.notImplemented()
        }
    }
}
