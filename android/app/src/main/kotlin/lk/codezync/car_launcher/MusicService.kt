package lk.codezync.car_launcher

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.MediaPlayer
import android.media.audiofx.AudioEffect
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/**
 * The launcher's own player: music files from USB / SD / internal storage
 * and internet radio streams. It publishes a normal media session, so the
 * home screen's music card, steering-wheel buttons and the equaliser all
 * work with it like with any other player.
 */
class MusicService : Service() {

    /** [key] names a music file for the play counts; null for radio. */
    data class Item(
        val title: String,
        val artist: String,
        val uri: String,
        val stream: Boolean,
        val key: String? = null,
    )

    companion object {
        private const val CHANNEL = "player"
        private const val NOTE_ID = 7
        private var pendingQueue: List<Item> = emptyList()
        private var pendingIndex = 0
        var instance: MusicService? = null
            private set

        fun play(ctx: Context, queue: List<Item>, index: Int) {
            pendingQueue = queue
            pendingIndex = index
            val i = Intent(ctx, MusicService::class.java).setAction("load")
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        /**
         * Carries on with what was playing last, also after a restart of the
         * unit. False when there is nothing to carry on with.
         */
        fun resumeLast(ctx: Context): Boolean {
            if (instance?.player == null && !SavedQueue.exists(ctx)) return false
            val i = Intent(ctx, MusicService::class.java).setAction("resume")
            return try {
                if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
                true
            } catch (_: IllegalStateException) {
                false // Android 12+: not while another app is on screen
            }
        }

        fun stop(ctx: Context) {
            ctx.startService(Intent(ctx, MusicService::class.java).setAction("stop"))
        }
    }

    /** For the moving bars; 0 while nothing plays. */
    val soundSession: Int
        get() = if (prepared && player?.isPlaying == true) player?.audioSessionId ?: 0 else 0

    /** An internet radio station is on, not a music file. */
    val onRadio: Boolean
        get() = queue.getOrNull(index)?.stream == true

    private var player: MediaPlayer? = null
    private lateinit var session: MediaSession
    private lateinit var audio: AudioManager
    private var focus: AudioFocusRequest? = null
    private var queue: List<Item> = emptyList()
    private var index = 0
    private var prepared = false
    private var playWhenReady = true

    private lateinit var saved: SavedQueue
    private val main = Handler(Looper.getMainLooper())

    /** Where to start the next song that gets ready, in ms. */
    private var startAt = 0

    /** Last known position of the current song, in ms. */
    private var place = 0

    /** The current song could not be opened or broke off. */
    private var broken = false

    /** Tries left to open the resumed song: USB and internet wake up late. */
    private var retries = 0
    private val retry = Runnable { load(true) }

    /** Seconds of the current song heard so far; -1 once it is counted. */
    private var heard = 0

    private val saveTick = object : Runnable {
        override fun run() {
            savePlace()
            if (heard >= 0) {
                heard += 5
                if (heard >= 30) countPlay()
            }
            main.postDelayed(this, 5000)
        }
    }

    private fun countPlay() {
        if (heard < 0) return
        heard = -1
        queue.getOrNull(index)?.key?.let { PlayCounts.add(this, it) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        saved = SavedQueue(this)
        ProblemLog.install(this)
        AudioFx.init(this)
        audio = getSystemService(AUDIO_SERVICE) as AudioManager
        session = MediaSession(this, "CarLauncherPlayer").apply {
            setCallback(object : MediaSession.Callback() {
                // Wheel buttons some units send straight to the music player,
                // past the key handling: noted for the head unit log.
                override fun onMediaButtonEvent(intent: Intent): Boolean {
                    @Suppress("DEPRECATION")
                    val e = intent.getParcelableExtra<android.view.KeyEvent>(Intent.EXTRA_KEY_EVENT)
                    if (e != null && e.action == android.view.KeyEvent.ACTION_DOWN && e.repeatCount == 0) {
                        UnitReport.note(
                            this@MusicService,
                            "media button ${android.view.KeyEvent.keyCodeToString(e.keyCode)} " +
                                "to the launcher's player, from \"${e.device?.name ?: "device ${e.deviceId}"}\"",
                        )
                    }
                    return super.onMediaButtonEvent(intent)
                }
                override fun onPlay() = resume()
                override fun onPause() = pause()
                override fun onSkipToNext() = skip(1)
                override fun onSkipToPrevious() = skip(-1)
                override fun onStop() = shutdown()
                override fun onSeekTo(pos: Long) {
                    if (prepared) player?.seekTo(pos.toInt()); publish()
                }
            })
            isActive = true
        }
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Music player", NotificationManager.IMPORTANCE_LOW)
            )
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Must go foreground straight away after startForegroundService().
        goForeground()
        when (intent?.action) {
            "load" -> {
                queue = pendingQueue
                index = pendingIndex.coerceIn(0, (queue.size - 1).coerceAtLeast(0))
                saved.saveItems(queue)
                play()
            }
            "resume" -> resumeLast()
            "toggle" -> if (player?.isPlaying == true) pause() else resume()
            "next" -> skip(1)
            "prev" -> skip(-1)
            "stop" -> shutdown()
        }
        return START_NOT_STICKY
    }

    /** Plays the song at [index] from its beginning. */
    private fun play() {
        startAt = 0
        place = 0
        heard = 0
        retries = 0
        queue.getOrNull(index)?.let { saved.savePlace(it.uri, index, 0) }
        load(true)
    }

    private fun resumeLast() {
        val item = queue.getOrNull(index)
        if (item != null) {
            if (player?.isPlaying == true) return
            // A paused radio connection is dead by now: open it again.
            if (item.stream || !prepared) {
                retries = 20
                load(true)
            } else {
                resume()
            }
            return
        }
        saved.read { s ->
            main.post {
                if (instance !== this || queue.isNotEmpty()) return@post // something was chosen
                if (s == null) return@post shutdown()
                queue = s.items
                index = s.index
                startAt = s.position
                if (startAt >= 30_000) heard = -1 // counted before the restart
                retries = 20
                load(true)
            }
        }
    }

    private fun savePlace() {
        val item = queue.getOrNull(index) ?: return
        if (!prepared) return
        place = if (item.stream) 0 else player?.currentPosition ?: 0
        saved.savePlace(item.uri, index, place)
    }

    /** The song can't be opened: try again a little later, or say so. */
    private fun failed(message: String) {
        // Broke off half-way, such as a USB stick losing power: go on from there.
        if (prepared) startAt = place
        prepared = false
        broken = true
        if (retries > 0 && playWhenReady) {
            retries--
            main.postDelayed(retry, 3000)
            publish(buffering = true)
        } else {
            publish(error = message)
        }
    }

    private fun load(play: Boolean) {
        main.removeCallbacks(retry)
        val item = queue.getOrNull(index) ?: return shutdown()
        player?.release()
        prepared = false
        broken = false
        playWhenReady = play
        val p = MediaPlayer()
        player = p
        p.audioSessionId = soundId
        p.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
        )
        p.setOnPreparedListener {
            prepared = true
            retries = 0
            if (!item.stream && startAt in 1 until it.duration) it.seekTo(startAt)
            startAt = 0
            announceSession(it.audioSessionId)
            if (playWhenReady) resume() else publish()
        }
        p.setOnCompletionListener {
            if (!item.stream) {
                countPlay() // songs shorter than 30 s
                skip(1)
            }
        }
        p.setOnErrorListener { _, _, _ ->
            failed("Can't play ${item.title}")
            true
        }
        try {
            p.setDataSource(this, Uri.parse(item.uri))
            p.prepareAsync()
            publish(buffering = true)
        } catch (e: Exception) {
            failed("Can't open ${item.title}")
        }
    }

    /**
     * One for all songs: a new one for every song left its equaliser behind
     * each time, until Android had no memory left for effects.
     */
    private val soundId by lazy { audio.generateAudioSessionId() }
    private var announced = false

    private fun announceSession(id: Int) {
        AudioFx.open(id) // again, as other players may have pushed it out
        if (announced) return
        announced = true
        tellSession(AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION, id)
    }

    private fun closeSession() {
        if (!announced) return
        announced = false
        AudioFx.close(soundId)
        tellSession(AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION, soundId)
    }

    private fun tellSession(action: String, id: Int) {
        sendBroadcast(
            Intent(action)
                .putExtra(AudioEffect.EXTRA_AUDIO_SESSION, id)
                .putExtra(AudioEffect.EXTRA_PACKAGE_NAME, packageName)
                .putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC)
        )
    }

    // One request for the whole session: asking again with a new request
    // makes Android send "focus lost" to our own earlier one, which paused
    // playback straight after pressing play.
    private val focusRequest by lazy {
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
            )
            .setOnAudioFocusChangeListener { change ->
                when (change) {
                    AudioManager.AUDIOFOCUS_LOSS,
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> pause()
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> player?.setVolume(0.3f, 0.3f)
                    AudioManager.AUDIOFOCUS_GAIN -> player?.setVolume(1f, 1f)
                }
            }
            .build()
    }

    private fun requestFocus(): Boolean {
        focus = focusRequest
        return audio.requestAudioFocus(focusRequest) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    private fun resume() {
        val p = player ?: return
        if (broken) return load(true)
        if (!prepared) { playWhenReady = true; return }
        if (!requestFocus()) return
        p.setVolume(1f, 1f)
        p.start()
        main.removeCallbacks(saveTick)
        savePlace()
        main.postDelayed(saveTick, 5000)
        publish()
    }

    private fun pause() {
        playWhenReady = false
        main.removeCallbacks(retry)
        main.removeCallbacks(saveTick)
        if (prepared && player?.isPlaying == true) player?.pause()
        savePlace()
        publish()
    }

    private fun skip(by: Int) {
        if (queue.isEmpty()) return
        // "Previous" restarts the song when more than 3 s in. A radio station
        // has no beginning, so there it always changes the station.
        if (by < 0 && !queue[index].stream && prepared && (player?.currentPosition ?: 0) > 3000) {
            player?.seekTo(0); publish(); return
        }
        index = (index + by + queue.size) % queue.size
        play()
    }

    private fun shutdown() {
        savePlace()
        main.removeCallbacksAndMessages(null)
        player?.release()
        player = null
        prepared = false
        closeSession()
        focus?.let { audio.abandonAudioFocusRequest(it) }
        session.isActive = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        player?.release()
        closeSession()
        session.release()
        instance = null
        super.onDestroy()
    }

    // ---- Session state and notification -------------------------------------

    private fun publish(buffering: Boolean = false, error: String? = null) {
        val item = queue.getOrNull(index)
        val p = player
        val playing = prepared && p?.isPlaying == true
        session.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, item?.title ?: "")
                .putString(MediaMetadata.METADATA_KEY_ARTIST, error ?: item?.artist ?: "")
                .putLong(
                    MediaMetadata.METADATA_KEY_DURATION,
                    if (prepared && item?.stream == false) (p?.duration ?: 0).toLong() else 0L,
                )
                .build()
        )
        val state = when {
            error != null -> PlaybackState.STATE_ERROR
            buffering -> PlaybackState.STATE_BUFFERING
            playing -> PlaybackState.STATE_PLAYING
            else -> PlaybackState.STATE_PAUSED
        }
        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
                        PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_SKIP_TO_NEXT or
                        PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_STOP or
                        PlaybackState.ACTION_SEEK_TO
                )
                .setState(state, if (prepared) (p?.currentPosition ?: 0).toLong() else 0L, 1f)
                .build()
        )
        goForeground()
    }

    private fun action(name: String, icon: Int, title: String): Notification.Action {
        val pi = PendingIntent.getService(
            this, name.hashCode(),
            Intent(this, MusicService::class.java).setAction(name),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Action.Builder(
            android.graphics.drawable.Icon.createWithResource(this, icon), title, pi
        ).build()
    }

    private fun goForeground() {
        val item = queue.getOrNull(index)
        val playing = prepared && player?.isPlaying == true
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        val note = b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(item?.title ?: "Music")
            .setContentText(item?.artist ?: "")
            .setContentIntent(open)
            .setOngoing(playing)
            .addAction(action("prev", android.R.drawable.ic_media_previous, "Previous"))
            .addAction(
                if (playing) action("toggle", android.R.drawable.ic_media_pause, "Pause")
                else action("toggle", android.R.drawable.ic_media_play, "Play")
            )
            .addAction(action("next", android.R.drawable.ic_media_next, "Next"))
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTE_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTE_ID, note)
        }
    }
}
