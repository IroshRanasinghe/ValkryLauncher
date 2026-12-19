package lk.codezync.car_launcher

import android.content.ComponentName
import android.content.Context
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState

/**
 * Lets a YouTube video carry on when YouTube is opened again.
 *
 * YouTube stops its video when another app comes to the front (only YouTube
 * Premium plays on in the background), refuses to play while it is hidden, and
 * stays stopped when it is opened again. So the launcher remembers that a video
 * was playing, and asks for it to play once YouTube is back on the screen.
 *
 * Back is different: it closes YouTube, and the video is lost for good, so
 * there is nothing left to play. So while a video plays, Back goes home
 * instead ([backGoesHome]), which leaves YouTube open behind the launcher.
 */
class VideoResume {

    enum class State { PLAYING, BUFFERING, PAUSED, STOPPED }
    enum class Step { PLAY, WAIT, DONE }

    private var wasPlaying = false

    /**
     * The launcher is coming to the front. YouTube only stops after this, so a
     * video that was being watched still plays, and a paused one was paused by
     * the user. [sentHome]: Back on a playing video brought the launcher up.
     */
    fun launcherShown(youtube: State, sentHome: Boolean = false) {
        if (sentHome) {
            wasPlaying = true
            return
        }
        when (youtube) {
            State.PLAYING, State.BUFFERING -> wasPlaying = true
            State.PAUSED -> wasPlaying = false
            State.STOPPED -> {} // back from some other app
        }
    }

    /** The user paused [pkg] from the launcher. */
    fun paused(pkg: String) {
        if (pkg == YOUTUBE) wasPlaying = false
    }

    /** [pkg] was opened. True when its video should carry on. */
    fun opened(pkg: String, otherPlaying: Boolean): Boolean {
        if (pkg != YOUTUBE) return false
        return (wasPlaying && !otherPlaying).also { wasPlaying = false }
    }

    /** What to do next, with YouTube on the screen. [sent]: play was asked before. */
    fun step(youtube: State, sent: Boolean): Step = when (youtube) {
        State.PLAYING -> Step.DONE
        State.BUFFERING -> Step.WAIT
        State.PAUSED -> if (sent) Step.DONE else Step.PLAY
        State.STOPPED -> Step.PLAY
    }

    companion object {
        const val YOUTUBE = "com.google.android.youtube"

        /**
         * Back was pressed with [foreground] on the screen. True when it should
         * go home instead: YouTube is showing and playing a video.
         */
        fun backGoesHome(foreground: String?, youtube: State): Boolean =
            foreground == YOUTUBE && (youtube == State.PLAYING || youtube == State.BUFFERING)

        /** What YouTube is doing, from its media session among [sessions]. */
        fun youtube(sessions: List<MediaController>): State =
            when (sessions.firstOrNull { it.packageName == YOUTUBE }?.playbackState?.state) {
                PlaybackState.STATE_PLAYING -> State.PLAYING
                PlaybackState.STATE_BUFFERING -> State.BUFFERING
                PlaybackState.STATE_PAUSED -> State.PAUSED
                else -> State.STOPPED
            }

        /** Every app's media session. Empty without notification access. */
        fun sessions(context: Context): List<MediaController> = try {
            (context.getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager)
                .getActiveSessions(ComponentName(context, MediaListenerService::class.java))
        } catch (e: SecurityException) {
            emptyList()
        }

        /** Back on a playing video sent the launcher up: MainActivity.onStart reads it. */
        @Volatile var sentHome = false
    }
}
