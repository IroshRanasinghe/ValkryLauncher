package lk.codezync.car_launcher

/**
 * Lets a YouTube video carry on when YouTube is opened again.
 *
 * YouTube stops its video when another app comes to the front (only YouTube
 * Premium plays on in the background), refuses to play while it is hidden, and
 * stays stopped when it is opened again. So the launcher remembers that a video
 * was playing, and asks for it to play once YouTube is back on the screen.
 */
class VideoResume {

    enum class State { PLAYING, BUFFERING, PAUSED, STOPPED }
    enum class Step { PLAY, WAIT, DONE }

    private var wasPlaying = false

    /**
     * The launcher is coming to the front. YouTube only stops after this, so a
     * video that was being watched still plays, and a paused one was paused by
     * the user.
     */
    fun launcherShown(youtube: State) {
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
    }
}
