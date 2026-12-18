package lk.codezync.car_launcher

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

/**
 * Method channel "car_launcher/voice": plays the recorded welcome, a list of
 * files one after another (a chime first, then sentences). A path starting
 * with "/" is a downloaded voice file; anything else is a Flutter asset.
 *
 * Downloaded voices live in files/voice/<speaker>/, unpacked from the zip
 * the app downloaded ("installPack").
 *
 * Never over other sound: when music, the radio or a call is already playing
 * it answers "busy" without a sound. Answers "done" when it played to the end
 * and "stopped" when a tap, a call or another app took over.
 */
class WelcomeVoice(context: Context, messenger: BinaryMessenger) {
    private val context = context.applicationContext
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private var pending: MethodChannel.Result? = null
    private var queue: List<String> = emptyList()
    private var index = 0
    private val io = Executors.newSingleThreadExecutor()

    // Replies from [io]: apart from [main], whose messages stop() clears.
    private val replies = Handler(Looper.getMainLooper())
    private val voiceDir = File(this.context.filesDir, "voice")

    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS ||
            change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
        ) main.post { finish("stopped") }
    }

    init {
        MethodChannel(messenger, "car_launcher/voice").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "speak" -> speak(
                        call.argument<List<String>>("files") ?: emptyList(),
                        (call.argument<Double>("volume") ?: 0.8).toFloat(),
                        call.argument<Boolean>("chime") == true,
                        call.argument<Int>("chimeGap") ?: 350,
                        call.argument<Int>("gap") ?: 250,
                        result,
                    )
                    "stop" -> {
                        finish("stopped")
                        result.success(null)
                    }
                    "busy" -> result.success(busy())
                    "voiceDir" -> result.success(voiceDir.absolutePath)
                    "installPack" -> {
                        val zip = File(call.argument<String>("zip")!!)
                        val speaker = call.argument<String>("speaker")!!
                        io.execute {
                            val ok = try {
                                install(zip, speaker)
                                true
                            } catch (e: Exception) {
                                false
                            } finally {
                                zip.delete()
                            }
                            replies.post { result.success(ok) }
                        }
                    }
                    "removePack" -> {
                        val speaker = call.argument<String>("speaker")!!
                        io.execute {
                            File(voiceDir, speaker).deleteRecursively()
                            replies.post { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                finish("stopped")
                result.error("failed", e.message, null)
            }
        }
    }

    /** Music, the radio or a call already playing. */
    private fun busy(): Boolean =
        audio.isMusicActive || audio.mode != AudioManager.MODE_NORMAL

    private var volume = 0.8f
    private var chimeGap = 350
    private var gap = 250
    private var chime = false

    private fun speak(
        files: List<String>,
        volume: Float,
        chime: Boolean,
        chimeGap: Int,
        gap: Int,
        result: MethodChannel.Result,
    ) {
        finish("stopped")
        if (files.isEmpty()) return result.success("done")
        if (busy()) return result.success("busy")
        if (!holdFocus()) return result.success("busy")
        this.volume = volume.coerceIn(0f, 1f)
        this.chime = chime
        this.chimeGap = chimeGap
        this.gap = gap
        queue = files
        index = 0
        pending = result
        playNext()
    }

    private fun playNext() {
        if (pending == null) return
        if (index >= queue.size) return finish("done")
        val file = queue[index++]
        val p = MediaPlayer()
        player = p
        try {
            if (file.startsWith("/")) {
                p.setDataSource(file)
            } else {
                val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(file)
                context.assets.openFd(key).use { fd ->
                    p.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                }
            }
            p.setAudioAttributes(attributes)
            p.setVolume(volume, volume)
            p.setOnCompletionListener {
                it.release()
                if (player === it) player = null
                val wait = if (chime && index == 1) chimeGap else gap
                main.postDelayed({ playNext() }, wait.toLong())
            }
            p.setOnErrorListener { mp, _, _ ->
                mp.release()
                if (player === mp) player = null
                main.post { playNext() }
                true
            }
            p.prepare()
            p.start()
        } catch (e: Exception) {
            // A missing clip (a car the voice doesn't know): skip it.
            p.release()
            if (player === p) player = null
            main.post { playNext() }
        }
    }

    /** Unpacks [zip] into voice/<speaker>, replacing what was there. */
    private fun install(zip: File, speaker: String) {
        require(speaker.matches(Regex("[a-z]+")))
        val tmp = File(voiceDir, "$speaker.new")
        tmp.deleteRecursively()
        tmp.mkdirs()
        val root = tmp.canonicalPath + File.separator
        ZipInputStream(zip.inputStream().buffered()).use { zin ->
            while (true) {
                val entry = zin.nextEntry ?: break
                if (entry.isDirectory) continue
                val out = File(tmp, entry.name.substringAfterLast('/'))
                // Only plain file names, never a path out of the folder.
                require(out.canonicalPath.startsWith(root))
                out.outputStream().use { zin.copyTo(it) }
            }
        }
        require(File(tmp, "lengths.json").exists())
        val dest = File(voiceDir, speaker)
        dest.deleteRecursively()
        if (!tmp.renameTo(dest)) throw IllegalStateException("rename")
    }

    private fun finish(how: String) {
        main.removeCallbacksAndMessages(null)
        player?.let {
            try {
                it.stop()
            } catch (_: IllegalStateException) {
            }
            it.release()
        }
        player = null
        releaseFocus()
        val r = pending
        pending = null
        queue = emptyList()
        r?.success(how)
    }

    private fun holdFocus(): Boolean {
        val gain = AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        return if (Build.VERSION.SDK_INT >= 26) {
            val req = AudioFocusRequest.Builder(gain)
                .setAudioAttributes(attributes)
                .setOnAudioFocusChangeListener(focusListener, main)
                .build()
            focus = req
            audio.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, gain) ==
                AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
    }

    private fun releaseFocus() {
        if (Build.VERSION.SDK_INT >= 26) {
            focus?.let { audio.abandonAudioFocusRequest(it) }
            focus = null
        } else {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(focusListener)
        }
    }
}
