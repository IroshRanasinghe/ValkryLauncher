package lk.codezync.car_launcher

import lk.codezync.car_launcher.VideoResume.Companion.YOUTUBE
import lk.codezync.car_launcher.VideoResume.State
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VideoResumeTest {
    private val video = VideoResume()

    @Test fun `a video that was playing carries on, once`() {
        video.launcherShown(State.PLAYING)
        assertTrue(video.opened(YOUTUBE, otherPlaying = false))
        assertFalse(video.opened(YOUTUBE, otherPlaying = false))
    }

    @Test fun `a video paused before leaving stays paused`() {
        video.launcherShown(State.PAUSED)
        assertFalse(video.opened(YOUTUBE, otherPlaying = false))
    }

    @Test fun `visiting another app in between does not matter`() {
        video.launcherShown(State.PLAYING)
        assertFalse(video.opened("com.google.android.apps.maps", otherPlaying = false))
        video.launcherShown(State.STOPPED) // YouTube stopped itself meanwhile
        assertTrue(video.opened(YOUTUBE, otherPlaying = false))
    }

    @Test fun `pausing it from the launcher is respected`() {
        video.launcherShown(State.PLAYING)
        video.paused(YOUTUBE)
        assertFalse(video.opened(YOUTUBE, otherPlaying = false))
    }

    @Test fun `music started since then is not interrupted`() {
        video.launcherShown(State.PLAYING)
        assertFalse(video.opened(YOUTUBE, otherPlaying = true))
    }

    @Test fun `play is sent until the video plays`() {
        assertEquals(VideoResume.Step.PLAY, video.step(State.STOPPED, sent = false))
        assertEquals(VideoResume.Step.PLAY, video.step(State.STOPPED, sent = true))
        assertEquals(VideoResume.Step.WAIT, video.step(State.BUFFERING, sent = true))
        assertEquals(VideoResume.Step.DONE, video.step(State.PLAYING, sent = false))
    }

    @Test fun `Back on a playing YouTube goes home, so YouTube keeps its video`() {
        assertTrue(VideoResume.backGoesHome(YOUTUBE, State.PLAYING))
        assertTrue(VideoResume.backGoesHome(YOUTUBE, State.BUFFERING))
    }

    @Test fun `Back works as usual otherwise`() {
        assertFalse(VideoResume.backGoesHome(YOUTUBE, State.PAUSED))
        assertFalse(VideoResume.backGoesHome(YOUTUBE, State.STOPPED))
        // YouTube Premium playing behind another app
        assertFalse(VideoResume.backGoesHome("com.google.android.apps.maps", State.PLAYING))
        assertFalse(VideoResume.backGoesHome(null, State.PLAYING))
    }

    @Test fun `a video sent home by Back carries on, whatever YouTube says by then`() {
        video.launcherShown(State.STOPPED, sentHome = true)
        assertTrue(video.opened(YOUTUBE, otherPlaying = false))
    }

    @Test fun `pausing right after it carried on is respected`() {
        assertEquals(VideoResume.Step.PLAY, video.step(State.PAUSED, sent = false))
        assertEquals(VideoResume.Step.DONE, video.step(State.PAUSED, sent = true))
    }
}
