package lk.codezync.car_launcher

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.IntentFilter
import android.content.Intent
import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.ToneGenerator
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var mediaSink: EventChannel.EventSink? = null
    private var controller: MediaController? = null
    private var sessionManager: MediaSessionManager? = null
    private var tone: ToneGenerator? = null
    private var sensors: SensorStream? = null

    // What's playing. Players report their position often, so the details and
    // the picture are only read again when the player says they changed.
    private var metadata: MediaMetadata? = null
    private var artOf: MediaMetadata? = null // only used on [io]
    private var artBytes: ByteArray? = null // only used on [io]
    private var systemChannel: MethodChannel? = null

    // ---- Car link (OBD adapter / door module over Bluetooth) ---------------
    private var carSink: EventChannel.EventSink? = null
    private val carLink by lazy { CarLink(applicationContext) { carSink?.success(it) } }
    private var pendingBtPermission: MethodChannel.Result? = null
    private var extra: ExtraChannel? = null
    private var sense: SenseChannel? = null
    private val sessionReceiver = AudioSessionReceiver()

    private fun hasBtPermission() = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
        checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (extra?.onPermissionsResult(requestCode) == true) return
        if (requestCode == 42) {
            pendingBtPermission?.success(hasBtPermission())
            pendingBtPermission = null
        }
    }

    // ---- Car start ----------------------------------------------------------
    // Looked for when the screen comes on and when the launcher comes to the
    // front, as not every unit tells about its screen.
    private val carStart by lazy { CarStartCheck(applicationContext) }
    private var pendingCarStart = CarStartCheck.Kind.NONE

    private fun checkCarStart() {
        val kind = carStart.check()
        if (kind == CarStartCheck.Kind.NONE) return
        pendingCarStart = maxOf(pendingCarStart, kind)
        // Flutter then asks which kind. While it is still starting it misses
        // this, and asks by itself.
        systemChannel?.invokeMethod("carStart", null)
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> carStart.screenOff()
                Intent.ACTION_SCREEN_ON -> checkCarStart()
            }
        }
    }

    // ---- Phone link ---------------------------------------------------------
    // A phone joining over Bluetooth, or a USB device (CarPlay / Android Auto
    // dongle or cable) being plugged in, lets the launcher open the phone
    // projection app.
    private val linkReceiver = object : BroadcastReceiver() {
        @Suppress("MissingPermission")
        override fun onReceive(context: Context, intent: Intent) {
            val info: Map<String, Any?> = when (intent.action) {
                android.bluetooth.BluetoothDevice.ACTION_ACL_CONNECTED -> {
                    val d: android.bluetooth.BluetoothDevice? =
                        if (Build.VERSION.SDK_INT >= 33)
                            intent.getParcelableExtra(android.bluetooth.BluetoothDevice.EXTRA_DEVICE, android.bluetooth.BluetoothDevice::class.java)
                        else @Suppress("DEPRECATION") intent.getParcelableExtra(android.bluetooth.BluetoothDevice.EXTRA_DEVICE)
                    val phone = try {
                        d?.bluetoothClass?.majorDeviceClass == android.bluetooth.BluetoothClass.Device.Major.PHONE
                    } catch (_: Exception) { true }
                    if (!phone) return
                    mapOf("kind" to "bluetooth", "name" to (try { d?.name } catch (_: Exception) { null }))
                }
                android.hardware.usb.UsbManager.ACTION_USB_DEVICE_ATTACHED -> {
                    val u: android.hardware.usb.UsbDevice? =
                        if (Build.VERSION.SDK_INT >= 33)
                            intent.getParcelableExtra(android.hardware.usb.UsbManager.EXTRA_DEVICE, android.hardware.usb.UsbDevice::class.java)
                        else @Suppress("DEPRECATION") intent.getParcelableExtra(android.hardware.usb.UsbManager.EXTRA_DEVICE)
                    mapOf(
                        "kind" to "usb",
                        "name" to (u?.productName ?: u?.deviceName),
                        "vendor" to (u?.vendorId ?: 0),
                    )
                }
                else -> return
            }
            systemChannel?.invokeMethod("phoneLink", info)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        extra?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ProblemLog.install(this)
        // Players announce their audio sessions so the equaliser can attach.
        val fx = IntentFilter().apply {
            addAction(android.media.audiofx.AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION)
            addAction(android.media.audiofx.AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION)
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(sessionReceiver, fx, RECEIVER_EXPORTED)
        else registerReceiver(sessionReceiver, fx)
        registerReceiver(
            screenReceiver,
            IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
            },
        )
        val link = IntentFilter().apply {
            addAction(android.bluetooth.BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(android.hardware.usb.UsbManager.ACTION_USB_DEVICE_ATTACHED)
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(linkReceiver, link, RECEIVER_EXPORTED)
        else registerReceiver(linkReceiver, link)
        UnitReport.listen(this)
    }

    private val listenerComponent by lazy { ComponentName(this, MediaListenerService::class.java) }

    private val controllerCallback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) {
            this@MainActivity.metadata = metadata
            pushMedia()
        }
        override fun onPlaybackStateChanged(state: PlaybackState?) = pushMedia()
        override fun onSessionDestroyed() = refreshSessions()
    }

    private val sessionsListener =
        MediaSessionManager.OnActiveSessionsChangedListener { refreshSessions() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        extra = ExtraChannel(this, messenger).also {
            flutterEngine.platformViewsController.registry
                .registerViewFactory("car_launcher/widget", it.widgets.Factory())
            it.widgets.start()
        }
        MoreChannel(this, messenger, extra!!)
        UpdateChannel(this, messenger, extra!!)
        sense = SenseChannel(this, messenger, extra!!)
        WelcomeVoice(this, messenger)
        VolumeChannel(this, messenger)
        WheelKeys.attach(this, messenger)
        EventChannel(messenger, "car_launcher/visualizer").setStreamHandler(SoundBars(this))

        val channel = MethodChannel(messenger, "car_launcher/system")
        systemChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "openUri" -> {
                    val ok = try {
                        startActivity(
                            Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("uri")))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        true
                    } catch (e: Exception) {
                        false
                    }
                    result.success(ok)
                }
                "btPermission" -> {
                    if (hasBtPermission()) {
                        result.success(true)
                    } else {
                        pendingBtPermission?.success(false)
                        pendingBtPermission = result
                        requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 42)
                    }
                }
                "btDevices" -> result.success(if (hasBtPermission()) carLink.bondedDevices() else emptyList())
                "carLinkConnect" -> {
                    val address = call.argument<String>("address")!!
                    val bluetooth = !address.startsWith("tcp:") && !address.startsWith("usb:")
                    if (bluetooth && !hasBtPermission()) {
                        result.success(false)
                    } else {
                        carLink.connect(
                            address,
                            call.argument<String>("mode") ?: "obd",
                            call.argument<List<String>>("doorQuery") ?: emptyList(),
                            call.argument<List<String>>("doorRestore") ?: emptyList(),
                            call.argument<List<String>>("hybridQuery") ?: emptyList(),
                        )
                        result.success(true)
                    }
                }
                "carLinkDisconnect" -> {
                    carLink.disconnect()
                    result.success(true)
                }
                "carLinkSend" -> carLink.send(call.argument<String>("command")!!) { result.success(it) }
                "consumeCarStart" -> {
                    result.success(
                        when (pendingCarStart) {
                            CarStartCheck.Kind.NONE -> null
                            CarStartCheck.Kind.WAKE -> "wake"
                            CarStartCheck.Kind.START -> "start"
                        }
                    )
                    pendingCarStart = CarStartCheck.Kind.NONE
                }
                // Android sets this once the boot logo is gone.
                "screenReady" -> result.success(UnitSignals(this).one("prop:sys.boot_completed") == "1")
                "getApps" -> io.execute {
                    val apps = loadApps()
                    main.post { result.success(apps) }
                }
                "launch" -> result.success(launch(call.argument<String>("package")!!))
                "appInfo" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.parse("package:" + call.argument<String>("package")))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                    result.success(true)
                }
                "hasNotificationAccess" -> result.success(hasNotificationAccess())
                "isDefaultHome" -> {
                    val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
                    val info = packageManager.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)
                    result.success(info?.activityInfo?.packageName == packageName)
                }
                "openNotificationAccess" -> {
                    startActivity(
                        Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                    result.success(true)
                }
                "openSystemSettings" -> {
                    startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "openBluetoothSettings" -> {
                    startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "openHomeSettings" -> {
                    startActivity(Intent(Settings.ACTION_HOME_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "mediaCommand" -> {
                    val t = controller?.transportControls
                    val command = call.argument<String>("command")
                    if (command == "pause" || (command == "toggle" &&
                            controller?.playbackState?.state == PlaybackState.STATE_PLAYING)
                    ) controller?.let { videoResume.paused(it.packageName) }
                    when (command) {
                        "play" -> t?.play()
                        "pause" -> t?.pause()
                        "toggle" ->
                            if (controller?.playbackState?.state == PlaybackState.STATE_PLAYING) t?.pause()
                            else t?.play()
                        "next" -> t?.skipToNext()
                        "previous" -> t?.skipToPrevious()
                    }
                    result.success(t != null)
                }
                "mediaSeek" -> {
                    val c = controller
                    c?.transportControls?.seekTo(call.argument<Number>("position")!!.toLong())
                    result.success(c != null)
                }
                "openMediaApp" -> {
                    // Another app may have started since the card was drawn.
                    refreshSessions()
                    val c = controller
                    result.success(
                        when {
                            c == null -> false
                            // The own player is a screen of this app.
                            c.packageName == packageName ->
                                if (MusicService.instance?.onRadio == true) "builtin:radio" else "builtin:music"
                            else -> openPlayer(c)
                        }
                    )
                }
                "tick" -> {
                    if (tone == null) tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 90)
                    tone?.startTone(ToneGenerator.TONE_PROP_BEEP, 90)
                    result.success(true)
                }
                "beep" -> {
                    if (tone == null) tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 90)
                    tone?.startTone(ToneGenerator.TONE_PROP_BEEP2, 400)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "car_launcher/messages").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                MediaListenerService.onMessage = { events.success(it) }
            }

            override fun onCancel(arguments: Any?) {
                MediaListenerService.onMessage = null
            }
        })

        EventChannel(messenger, "car_launcher/calls").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                MediaListenerService.onCall = { events.success(it) }
            }

            override fun onCancel(arguments: Any?) {
                MediaListenerService.onCall = null
            }
        })

        EventChannel(messenger, "car_launcher/sensors").setStreamHandler(
            SensorStream(this).also { sensors = it })
        EventChannel(messenger, "car_launcher/gnss").setStreamHandler(GnssStream(this))

        EventChannel(messenger, "car_launcher/car").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                carSink = events
                events.success(carLink.lastState)
            }

            override fun onCancel(arguments: Any?) {
                carSink = null
            }
        })

        EventChannel(messenger, "car_launcher/nav").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                MediaListenerService.onNav = { events.success(it ?: mapOf("active" to false)) }
                events.success(MediaListenerService.lastNav ?: mapOf("active" to false))
            }

            override fun onCancel(arguments: Any?) {
                MediaListenerService.onNav = null
            }
        })

        EventChannel(messenger, "car_launcher/media").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                mediaSink = events
                startMediaWatch()
            }

            override fun onCancel(arguments: Any?) {
                mediaSink = null
            }
        })
    }

    override fun onStart() {
        super.onStart()
        sensors?.background = false
        stopVideoResume()
        videoResume.launcherShown(videoState(activeSessions()))
    }

    override fun onStop() {
        super.onStop()
        sensors?.background = true
        // The launcher is covered, so YouTube is on the screen by now.
        if (videoResumePending) main.postDelayed(videoResumer, VIDEO_RESUME_MS)
    }

    override fun onPause() {
        super.onPause()
        OverlayService.launcherVisible = false
        WheelKeys.stopLearning()
    }

    override fun onResume() {
        super.onResume()
        OverlayService.launcherVisible = true
        checkCarStart()
        // Notification access may have just been granted in Settings.
        if (mediaSink != null) startMediaWatch()
    }

    // Steering wheel buttons while the accessibility service is off.
    // Then the volume keys: the launcher's own pop-up instead of Android's.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // With the service on, it has already seen this key.
        if (!WheelKeyService.connected) {
            UnitReport.key(this, event)
            if (WheelKeys.handle(event)) return true
        }
        return VolumeChannel.instance?.handle(event) == true || super.dispatchKeyEvent(event)
    }

    // Home pressed: show the dashboard, not whichever screen was open.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.hasCategory(Intent.CATEGORY_HOME)) systemChannel?.invokeMethod("home", null)
    }

    // The launcher is the home screen: Back must never leave it.
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {}

    override fun onDestroy() {
        stopVideoResume()
        try {
            unregisterReceiver(screenReceiver)
            unregisterReceiver(sessionReceiver)
            unregisterReceiver(linkReceiver)
            unregisterReceiver(UnitReport.receiver)
        } catch (e: IllegalArgumentException) {
        }
        sessionManager?.removeOnActiveSessionsChangedListener(sessionsListener)
        controller?.unregisterCallback(controllerCallback)
        tone?.release()
        carLink.disconnect()
        sense?.stop()
        extra?.widgets?.stop()
        WheelKeys.detach()
        super.onDestroy()
    }

    // ---- Apps ---------------------------------------------------------------

    private fun loadApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .filter { it.activityInfo.packageName != packageName }
            .distinctBy { it.activityInfo.packageName }
            .map {
                val ai = it.activityInfo.applicationInfo
                mapOf(
                    "label" to it.loadLabel(pm).toString(),
                    "package" to it.activityInfo.packageName,
                    "icon" to drawableToPng(it.loadIcon(pm)),
                    // Came with the head unit (system image), not installed by the user.
                    "system" to (ai.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM != 0),
                    "category" to (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) ai.category else -1),
                )
            }
            .sortedBy { (it["label"] as String).lowercase() }
    }

    private fun drawableToPng(d: Drawable): ByteArray {
        val size = 128
        val bmp = if (d is BitmapDrawable && d.bitmap != null) {
            Bitmap.createScaledBitmap(d.bitmap, size, size, true)
        } else {
            Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also {
                val c = Canvas(it)
                d.setBounds(0, 0, size, size)
                d.draw(c)
            }
        }
        return ByteArrayOutputStream().use {
            bmp.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    }

    private fun launch(pkg: String): Boolean {
        val intent = packageManager.getLaunchIntentForPackage(pkg) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            resumeVideo(pkg)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** The player's own "now playing" screen if it names one, else the app. */
    private fun openPlayer(c: MediaController): Boolean {
        val screen = c.sessionActivity ?: return launch(c.packageName)
        return try {
            if (Build.VERSION.SDK_INT >= 34) {
                val o = android.app.ActivityOptions.makeBasic().setPendingIntentBackgroundActivityStartMode(
                    android.app.ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                startIntentSender(screen.intentSender, null, 0, 0, 0, o.toBundle())
            } else {
                startIntentSender(screen.intentSender, null, 0, 0, 0)
            }
            resumeVideo(c.packageName)
            true
        } catch (e: Exception) {
            launch(c.packageName)
        }
    }

    // ---- YouTube carries on -------------------------------------------------

    private val videoResume = VideoResume()
    private var videoResumePending = false
    private var videoResumeTries = 0

    /** [pkg] is being opened: [onStop] starts its video if it was playing. */
    private fun resumeVideo(pkg: String) {
        val otherPlaying = activeSessions().any {
            it.packageName != pkg && it.playbackState?.state == PlaybackState.STATE_PLAYING
        }
        if (videoResume.opened(pkg, otherPlaying)) videoResumePending = true
    }

    private fun stopVideoResume() {
        main.removeCallbacks(videoResumer)
        videoResumePending = false
        videoResumeTries = 0
    }

    // YouTube needs a moment before it listens, longer on a slow unit.
    private val videoResumer = object : Runnable {
        private var sent = false

        override fun run() {
            if (videoResumeTries++ == 0) sent = false
            val sessions = activeSessions()
            when (videoResume.step(videoState(sessions), sent)) {
                VideoResume.Step.DONE -> return stopVideoResume()
                VideoResume.Step.WAIT -> {}
                VideoResume.Step.PLAY ->
                    sessions.firstOrNull { it.packageName == VideoResume.YOUTUBE }?.let {
                        it.transportControls.play()
                        sent = true
                    }
            }
            if (videoResumeTries < VIDEO_RESUME_TRIES) main.postDelayed(this, VIDEO_RESUME_MS)
            else stopVideoResume()
        }
    }

    private fun videoState(sessions: List<MediaController>): VideoResume.State =
        when (sessions.firstOrNull { it.packageName == VideoResume.YOUTUBE }?.playbackState?.state) {
            PlaybackState.STATE_PLAYING -> VideoResume.State.PLAYING
            PlaybackState.STATE_BUFFERING -> VideoResume.State.BUFFERING
            PlaybackState.STATE_PAUSED -> VideoResume.State.PAUSED
            else -> VideoResume.State.STOPPED
        }

    /** Empty without notification access. */
    private fun activeSessions(): List<MediaController> = try {
        (getSystemService(MEDIA_SESSION_SERVICE) as MediaSessionManager).getActiveSessions(listenerComponent)
    } catch (e: SecurityException) {
        emptyList()
    }

    private companion object {
        const val VIDEO_RESUME_MS = 700L
        const val VIDEO_RESUME_TRIES = 8
    }

    // ---- Media (now playing) ------------------------------------------------

    private fun hasNotificationAccess(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        return enabled.contains(listenerComponent.flattenToString()) || enabled.contains(packageName)
    }

    private fun startMediaWatch() {
        if (!hasNotificationAccess()) {
            mediaSink?.success(mapOf("access" to false))
            return
        }
        val msm = getSystemService(MEDIA_SESSION_SERVICE) as MediaSessionManager
        if (sessionManager == null) {
            try {
                msm.addOnActiveSessionsChangedListener(sessionsListener, listenerComponent)
                sessionManager = msm
            } catch (e: SecurityException) {
                mediaSink?.success(mapOf("access" to false))
                return
            }
        }
        refreshSessions()
    }

    private fun refreshSessions() {
        val msm = sessionManager ?: return
        val sessions = try {
            msm.getActiveSessions(listenerComponent)
        } catch (e: SecurityException) {
            emptyList()
        }
        // Prefer whichever session is currently playing.
        val next = sessions.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            ?: sessions.firstOrNull()
        if (next?.sessionToken != controller?.sessionToken) {
            controller?.unregisterCallback(controllerCallback)
            controller = next
            controller?.registerCallback(controllerCallback, main)
            metadata = controller?.metadata
        }
        pushMedia()
    }

    private fun pushMedia() {
        val sink = mediaSink ?: return
        val c = controller
        if (c == null) {
            sink.success(mapOf("access" to true, "active" to false))
            return
        }
        val md = metadata
        io.execute {
            if (md !== artOf) {
                val art = md?.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
                    ?: md?.getBitmap(MediaMetadata.METADATA_KEY_ART)
                artBytes = art?.let {
                    val scaled = Bitmap.createScaledBitmap(it, 256, 256 * it.height / maxOf(it.width, 1), true)
                    ByteArrayOutputStream().use { out ->
                        scaled.compress(Bitmap.CompressFormat.JPEG, 85, out); out.toByteArray()
                    }
                }
                artOf = md
            }
            val ps = c.playbackState
            val playing = ps?.state == PlaybackState.STATE_PLAYING
            // Position now, extrapolated from the last update while playing.
            var pos = ps?.position ?: 0L
            if (ps != null && playing && ps.lastPositionUpdateTime > 0) {
                pos += ((SystemClock.elapsedRealtime() - ps.lastPositionUpdateTime) * ps.playbackSpeed).toLong()
            }
            val payload = mapOf(
                "access" to true,
                "active" to true,
                "title" to (md?.getString(MediaMetadata.METADATA_KEY_TITLE) ?: ""),
                "artist" to (md?.getString(MediaMetadata.METADATA_KEY_ARTIST)
                    ?: md?.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST) ?: ""),
                "playing" to playing,
                "position" to maxOf(pos, 0L),
                "duration" to (md?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0L),
                "speed" to (ps?.playbackSpeed?.toDouble() ?: 1.0),
                "canSeek" to ((ps?.actions ?: 0L) and PlaybackState.ACTION_SEEK_TO != 0L),
                "package" to c.packageName,
                "art" to artBytes,
            )
            main.post { mediaSink?.success(payload) }
        }
    }
}
