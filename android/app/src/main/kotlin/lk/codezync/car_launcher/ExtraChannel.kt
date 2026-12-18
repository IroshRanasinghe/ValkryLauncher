package lk.codezync.car_launcher

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Method channel "car_launcher/extra": audio, player, overlay, widgets,
 * files and other features added on top of the basic launcher.
 */
class ExtraChannel(private val activity: Activity, messenger: BinaryMessenger) {

    private val io = Executors.newSingleThreadExecutor()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    val channel = MethodChannel(messenger, "car_launcher/extra")
    val widgets = WidgetHost(activity)

    private var nextCode = 1000
    private val permissionCallbacks = HashMap<Int, () -> Unit>()
    private val resultCallbacks = HashMap<Int, (Int, Intent?) -> Unit>()

    private val audio get() = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager

    init {
        AudioFx.init(activity)
        EventChannel(messenger, "car_launcher/unitLog")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    UnitReport.live = { events.success(it) }
                }

                override fun onCancel(arguments: Any?) {
                    UnitReport.live = null
                }
            })
        channel.setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("failed", e.message, null)
            }
        }
    }

    // ---- Helpers for permissions and activity results ------------------------

    fun requestPermissions(perms: Array<String>, done: () -> Unit) {
        val missing = perms.filter {
            activity.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) return done()
        val code = nextCode++
        permissionCallbacks[code] = done
        activity.requestPermissions(missing.toTypedArray(), code)
    }

    fun startForResult(intent: Intent, done: (Int, Intent?) -> Unit) {
        val code = nextCode++
        resultCallbacks[code] = done
        try {
            activity.startActivityForResult(intent, code)
        } catch (e: Exception) {
            resultCallbacks.remove(code)
            done(Activity.RESULT_CANCELED, null)
        }
    }

    /**
     * Lets the driver pick a file of one of [mimes]; [done] gets null when
     * nothing was picked. Android's own picker first, showing the unit's
     * internal storage, which Android 7 to 10 hide unless asked. Some head
     * units leave that picker out of their Android: then any app that picks
     * files, such as the unit's file manager or gallery.
     */
    fun pickFile(mimes: Array<String>, done: (android.net.Uri?) -> Unit) {
        fun Intent.files() = apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimes.singleOrNull() ?: "*/*"
            if (mimes.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, mimes)
        }
        val own = Intent(Intent.ACTION_OPEN_DOCUMENT).files()
            .putExtra("android.provider.extra.SHOW_ADVANCED", true)
            .putExtra("android.content.extra.SHOW_ADVANCED", true) // Android 7-9
        val any = Intent(Intent.ACTION_GET_CONTENT).files()
        val picked = { code: Int, data: Intent? ->
            done(if (code == Activity.RESULT_OK) data?.data else null)
        }
        if (tryStartForResult(own, picked) || tryStartForResult(any, picked)) return
        android.widget.Toast.makeText(
            activity,
            "This unit has no app for choosing files. Install a file manager, then try again.",
            android.widget.Toast.LENGTH_LONG,
        ).show()
        done(null)
    }

    /** False when no app on the unit opens [intent]. */
    private fun tryStartForResult(intent: Intent, done: (Int, Intent?) -> Unit): Boolean {
        val code = nextCode++
        resultCallbacks[code] = done
        return try {
            activity.startActivityForResult(intent, code)
            true
        } catch (e: android.content.ActivityNotFoundException) {
            resultCallbacks.remove(code)
            false
        }
    }

    fun onPermissionsResult(code: Int): Boolean {
        val cb = permissionCallbacks.remove(code) ?: return false
        cb(); return true
    }

    fun onActivityResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        val cb = resultCallbacks.remove(code) ?: return false
        cb(resultCode, data); return true
    }

    private fun granted(p: String) =
        activity.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private val audioPermission =
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE

    // ---- Calls -----------------------------------------------------------------

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Equaliser
            "eqInfo" -> result.success(AudioFx.info())
            "eqSet" -> {
                AudioFx.set(
                    call.argument<Boolean>("enabled") ?: false,
                    call.argument<List<Int>>("levels") ?: emptyList(),
                    call.argument<Int>("bass") ?: 0,
                    call.argument<Int>("loud") ?: 0,
                )
                result.success(true)
            }
            "eqPreset" -> result.success(AudioFx.presetLevels(call.argument<Int>("index") ?: 0))

            // Volume (speed-sensitive volume)
            "volume" -> result.success(
                mapOf(
                    "value" to audio.getStreamVolume(AudioManager.STREAM_MUSIC),
                    "max" to audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC),
                )
            )
            "setVolume" -> {
                audio.setStreamVolume(AudioManager.STREAM_MUSIC, call.argument<Int>("value")!!, 0)
                result.success(true)
            }

            // Music files
            "musicPermission" -> {
                val perms = mutableListOf(audioPermission)
                if (Build.VERSION.SDK_INT >= 33) perms.add(Manifest.permission.POST_NOTIFICATIONS)
                requestPermissions(perms.toTypedArray()) { result.success(granted(audioPermission)) }
            }
            "hasMusicPermission" -> result.success(granted(audioPermission))
            "musicLibrary" -> {
                if (!granted(audioPermission)) return result.success(emptyList<Any>())
                io.execute {
                    val tracks = loadTracks()
                    main.post { result.success(tracks) }
                }
            }
            "playQueue" -> {
                val raw = call.argument<List<Map<String, Any?>>>("queue") ?: emptyList()
                val queue = raw.map {
                    MusicService.Item(
                        title = it["title"] as? String ?: "",
                        artist = it["artist"] as? String ?: "",
                        uri = it["uri"] as String,
                        stream = it["stream"] == true,
                        key = it["key"] as? String,
                    )
                }
                MusicService.play(activity, queue, call.argument<Int>("index") ?: 0)
                result.success(true)
            }
            "playCounts" -> result.success(PlayCounts.all(activity))
            "clearPlayCounts" -> {
                PlayCounts.clear(activity)
                result.success(true)
            }
            "hasSoundPermission" -> result.success(granted(Manifest.permission.RECORD_AUDIO))
            "soundPermission" -> requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO)) {
                result.success(granted(Manifest.permission.RECORD_AUDIO))
            }

            // Problem reports
            "problems" -> io.execute {
                val list = ProblemLog.read(activity)
                main.post { result.success(list) }
            }
            "logProblem" -> {
                ProblemLog.add(activity, call.argument<String>("kind") ?: "App", call.argument<String>("text") ?: "")
                result.success(true)
            }
            "clearProblems" -> {
                ProblemLog.clear(activity)
                result.success(true)
            }
            // A Google Maps key is built in and the unit has Google services.
            "googleMaps" -> {
                val pm = activity.packageManager
                val key = pm.getApplicationInfo(activity.packageName, PackageManager.GET_META_DATA)
                    .metaData?.getString("com.google.android.geo.API_KEY")
                val services = try {
                    pm.getApplicationInfo("com.google.android.gms", 0).enabled
                } catch (e: PackageManager.NameNotFoundException) {
                    false
                }
                result.success(!key.isNullOrBlank() && services)
            }
            // Settings → Help → Head unit log
            "unitHeard" -> result.success(UnitReport.heard(activity))
            "unitClear" -> {
                UnitReport.clear(activity)
                result.success(true)
            }
            "unitNote" -> {
                UnitReport.note(activity, call.argument<String>("text") ?: "")
                result.success(true)
            }
            "unitCameraTest" -> requestPermissions(arrayOf(Manifest.permission.CAMERA)) {
                UnitReport.testCameras(activity) { result.success(true) }
            }
            "unitReport" -> io.execute {
                val text = try { UnitReport.text(activity) } catch (e: Exception) { "unreadable: $e" }
                main.post { result.success(text) }
            }
            "deviceInfo" -> {
                val info = activity.packageManager.getPackageInfo(activity.packageName, 0)
                val dm = activity.resources.displayMetrics
                result.success(
                    mapOf(
                        "app" to "${info.versionName} (${if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode})",
                        "android" to "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                        "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
                        "screen" to "${dm.widthPixels}x${dm.heightPixels} @${dm.densityDpi}dpi",
                        "carStarts" to CarStartCheck.history(activity),
                    )
                )
            }
            "resumePlayer" -> result.success(MusicService.resumeLast(activity))
            "stopPlayer" -> {
                MusicService.stop(activity)
                result.success(true)
            }

            // Floating speed bubble
            "canOverlay" -> result.success(OverlayService.canDraw(activity))
            "openOverlaySettings" -> {
                activity.startActivity(
                    Intent(
                        android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        android.net.Uri.parse("package:" + activity.packageName),
                    )
                )
                result.success(true)
            }
            "overlayStart" -> {
                if (!OverlayService.canDraw(activity)) return result.success(false)
                OverlayService.start(
                    activity,
                    call.argument<Int>("limit") ?: 0,
                    colourArg(call.argument<Any>("color")) ?: 0xFFFF7A1A.toInt(),
                    call.argument<Int>("size") ?: 96,
                    call.argument<Boolean>("miles") ?: false,
                    call.argument<Double>("factor") ?: 1.0,
                )
                result.success(true)
            }
            "overlayStop" -> {
                OverlayService.stop(activity)
                result.success(true)
            }

            // Two apps side by side (where the head unit supports split screen)
            "launchSplit" -> {
                val pm = activity.packageManager
                val a = pm.getLaunchIntentForPackage(call.argument<String>("primary") ?: "")
                val b = pm.getLaunchIntentForPackage(call.argument<String>("secondary") ?: "")
                if (a == null || b == null) return result.success(false)
                val flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT or Intent.FLAG_ACTIVITY_MULTIPLE_TASK
                try {
                    activity.startActivity(a.addFlags(flags))
                    main.postDelayed({
                        try { activity.startActivity(b.addFlags(flags)) } catch (_: Exception) {}
                    }, 700)
                    result.success(activity.isInMultiWindowMode || Build.VERSION.SDK_INT >= 24)
                } catch (e: Exception) {
                    result.success(false)
                }
            }

            // Home-screen widgets
            "widgetPick" -> widgets.pick(this) { result.success(it) }
            "widgetRemove" -> {
                widgets.remove(call.argument<Int>("id")!!)
                result.success(true)
            }
            "widgetLabel" -> result.success(widgets.label(call.argument<Int>("id")!!))

            // Wallpaper: copy a picked image into the app's files
            "pickWallpaper", "pickCarImage", "pickFuelQr" -> {
                // Each kind keeps only its latest picture.
                val prefix = when (call.method) {
                    "pickCarImage" -> "car_"
                    "pickFuelQr" -> "fuelqr_"
                    else -> "wallpaper_"
                }
                pickFile(arrayOf("image/*")) { uri ->
                    if (uri == null) return@pickFile result.success(null)
                    io.execute {
                        val path = try {
                            val f = File(activity.filesDir, "$prefix${System.currentTimeMillis()}.img")
                            activity.filesDir.listFiles()?.filter { it.name.startsWith(prefix) }
                                ?.forEach { it.delete() }
                            activity.contentResolver.openInputStream(uri)!!.use { inp ->
                                f.outputStream().use { inp.copyTo(it) }
                            }
                            f.absolutePath
                        } catch (e: Exception) {
                            null
                        }
                        main.post { result.success(path) }
                    }
                }
            }

            "deleteFile" -> {
                // Only files the app itself saved.
                val f = File(call.argument<String>("path")!!)
                result.success(f.parentFile == activity.filesDir && f.delete())
            }

            // Backup / restore of settings as a file the user chooses
            "saveDocument" -> {
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(call.argument<String>("type") ?: "application/json")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                val text = call.argument<String>("text") ?: ""
                startForResult(i) { code, data ->
                    val uri = data?.data
                    if (code != Activity.RESULT_OK || uri == null) return@startForResult result.success(false)
                    val ok = try {
                        activity.contentResolver.openOutputStream(uri, "wt")!!.use {
                            it.write(text.toByteArray())
                        }
                        true
                    } catch (e: Exception) {
                        false
                    }
                    result.success(ok)
                }
            }
            "openDocument" -> {
                pickFile(arrayOf("*/*")) { uri ->
                    if (uri == null) return@pickFile result.success(null)
                    val text = try {
                        activity.contentResolver.openInputStream(uri)!!.use {
                            String(it.readBytes().take(2_000_000).toByteArray())
                        }
                    } catch (e: Exception) {
                        null
                    }
                    result.success(text)
                }
            }

            // A 3D car file from the seller (a zip made by tool/car_turn/any_car.py):
            // unpacked into its own folder; the folder of the one before is deleted.
            "openCarFile" -> {
                pickFile(arrayOf("*/*")) { uri ->
                    if (uri == null) return@pickFile result.success(null)
                    io.execute {
                        val dir = File(activity.filesDir, "car3d_${System.currentTimeMillis()}")
                        val error = try {
                            unpackCar(uri, dir)
                        } catch (e: Exception) {
                            "That file could not be opened."
                        }
                        if (error != null) dir.deleteRecursively()
                        else activity.filesDir.listFiles()
                            ?.filter { it.isDirectory && it.name.startsWith("car3d_") && it != dir }
                            ?.forEach { it.deleteRecursively() }
                        main.post {
                            if (error == null) result.success(dir.absolutePath)
                            else result.error("car_file", error, null)
                        }
                    }
                }
            }
            "deleteCarFolder" -> {
                // Only a folder a car file was unpacked into.
                val f = File(call.argument<String>("path")!!)
                result.success(
                    f.parentFile == activity.filesDir && f.name.startsWith("car3d_") &&
                        f.deleteRecursively()
                )
            }

            // Screen brightness (needs "modify system settings")
            "canWriteSettings" -> result.success(android.provider.Settings.System.canWrite(activity))
            "openWriteSettings" -> {
                activity.startActivity(
                    Intent(
                        android.provider.Settings.ACTION_MANAGE_WRITE_SETTINGS,
                        android.net.Uri.parse("package:" + activity.packageName),
                    )
                )
                result.success(true)
            }
            "setBrightness" -> {
                val cr = activity.contentResolver
                if (!android.provider.Settings.System.canWrite(activity)) return result.success(false)
                android.provider.Settings.System.putInt(
                    cr, android.provider.Settings.System.SCREEN_BRIGHTNESS_MODE,
                    android.provider.Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL,
                )
                android.provider.Settings.System.putInt(
                    cr, android.provider.Settings.System.SCREEN_BRIGHTNESS,
                    (call.argument<Int>("value") ?: 128).coerceIn(5, 255),
                )
                result.success(true)
            }

            // Bring the launcher back to the front (after car-start apps)
            "bringToFront" -> {
                activity.startActivity(
                    Intent(activity, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                )
                result.success(true)
            }

            // Messages: settings used by the notification listener
            "setMessageSettings" -> {
                activity.getSharedPreferences("messages", Activity.MODE_PRIVATE).edit()
                    .putBoolean("popup", call.argument<Boolean>("popup") ?: true)
                    .putInt("read", call.argument<Int>("read") ?: 0)
                    .apply()
                result.success(true)
            }
            "openMessage" -> {
                val pi = MediaListenerService.messageIntents[call.argument<String>("key")]
                val ok = try { pi?.send(); pi != null } catch (e: Exception) { false }
                result.success(ok)
            }

            else -> result.notImplemented()
        }
    }

    /** Audio files on every storage volume (internal, SD card, USB drives). */
    private fun loadTracks(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val volumes = if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.getExternalVolumeNames(activity).toList()
        } else {
            listOf("external")
        }
        for (vol in volumes) {
            val base = if (Build.VERSION.SDK_INT >= 29) MediaStore.Audio.Media.getContentUri(vol)
            else MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            val cols = arrayOf(
                MediaStore.Audio.Media._ID,
                MediaStore.Audio.Media.TITLE,
                MediaStore.Audio.Media.ARTIST,
                MediaStore.Audio.Media.ALBUM,
                MediaStore.Audio.Media.DURATION,
                @Suppress("DEPRECATION") MediaStore.Audio.Media.DATA,
            )
            try {
                activity.contentResolver.query(
                    base, cols,
                    "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} > 20000",
                    null, MediaStore.Audio.Media.TITLE,
                )?.use { c ->
                    while (c.moveToNext()) {
                        val id = c.getLong(0)
                        val path = c.getString(5) ?: ""
                        out.add(
                            mapOf(
                                "id" to "$vol:$id",
                                "title" to (c.getString(1) ?: File(path).nameWithoutExtension),
                                "artist" to (c.getString(2)?.takeIf { it != "<unknown>" } ?: ""),
                                "album" to (c.getString(3) ?: ""),
                                "duration" to c.getLong(4),
                                "uri" to ContentUris.withAppendedId(base, id).toString(),
                                "folder" to (File(path).parentFile?.name ?: ""),
                                "volume" to vol,
                            )
                        )
                    }
                }
            } catch (_: Exception) {
            }
        }
        return out
    }

    /** Unpacks the car file at [uri] into [dir]; returns what is wrong with it, or null. */
    private fun unpackCar(uri: android.net.Uri, dir: File): String? {
        dir.mkdirs()
        val root = dir.canonicalPath + File.separator
        var total = 0L
        var count = 0
        activity.contentResolver.openInputStream(uri)!!.use { raw ->
            java.util.zip.ZipInputStream(raw.buffered()).use { zip ->
                while (true) {
                    val e = zip.nextEntry ?: break
                    if (++count > 2000) return "That file is too big to be a car file."
                    val f = File(dir, e.name)
                    // Nothing may land outside the folder.
                    if (!f.canonicalPath.startsWith(root)) return "That is not a car file."
                    if (e.isDirectory) { f.mkdirs(); continue }
                    f.parentFile?.mkdirs()
                    f.outputStream().use { out ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            val n = zip.read(buf)
                            if (n < 0) break
                            total += n
                            if (total > 100_000_000) return "That file is too big to be a car file."
                            out.write(buf, 0, n)
                        }
                    }
                }
            }
        }
        val info = File(dir, "car.txt")
        if (!info.exists() || !info.readText().startsWith("Car Launcher 3D car")) {
            return "That is not a car file. Car files end in .car"
        }
        return null
    }
}

/**
 * An ARGB colour sent from Dart. Flutter sends any int above 2^31 - 1 as a Long,
 * and every opaque colour is one, so reading it as an Int throws.
 */
internal fun colourArg(v: Any?): Int? = (v as? Number)?.toInt()
