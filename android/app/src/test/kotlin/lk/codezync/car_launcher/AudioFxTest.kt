package lk.codezync.car_launcher

import org.junit.Assert.assertEquals
import org.junit.Test

class AudioFxTest {
    @Test
    fun `nothing is let go while there is room`() {
        assertEquals(emptyList<Int>(), AudioFx.surplus(listOf(0, 10, 20), most = 4))
    }

    @Test
    fun `the oldest goes first, never the output mix`() {
        assertEquals(listOf(10), AudioFx.surplus(listOf(0, 10, 20, 30), most = 4))
        assertEquals(listOf(10, 20), AudioFx.surplus(listOf(0, 10, 20, 30, 40), most = 4))
    }

    @Test
    fun `many songs by a player that closes nothing stay within the limit`() {
        val open = mutableListOf(0)
        for (song in 1..50) {
            open.removeAll(AudioFx.surplus(open).toSet())
            open += song
        }
        assertEquals(listOf(0, 48, 49, 50), open)
    }
}
