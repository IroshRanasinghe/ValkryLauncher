package lk.codezync.car_launcher

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class UnitReportTest {
    // KeyEvent's codes, which the JVM test stubs can't give.
    private val keyA = 29
    private val key7 = 14
    private val mediaNext = 87
    private val volumeUp = 24

    @Test fun `typing is never noted`() {
        assertTrue(UnitReport.isTyping(keyA))
        assertTrue(UnitReport.isTyping(key7))
    }

    @Test fun `wheel keys are noted`() {
        assertFalse(UnitReport.isTyping(mediaNext))
        assertFalse(UnitReport.isTyping(volumeUp))
    }

    @Test fun `a normal back camera is shown`() =
        assertTrue(UnitReport.shownToApps("back", backwardCompatible = true))

    @Test fun `a camera facing nowhere known is hidden`() =
        assertFalse(UnitReport.shownToApps("unknown", backwardCompatible = true))

    @Test fun `a camera that isn't a normal one is hidden`() =
        assertFalse(UnitReport.shownToApps("external", backwardCompatible = false))

    @Test fun `the same thing again only counts up`() {
        var lines = UnitReport.add(emptyList(), "12-18 10:00:00", "key VOLUME_UP")
        lines = UnitReport.add(lines, "12-18 10:00:01", "key VOLUME_UP")
        lines = UnitReport.add(lines, "12-18 10:00:02", "key VOLUME_UP")
        assertEquals(listOf("12-18 10:00:02 key VOLUME_UP ×3"), lines)
    }

    @Test fun `something else starts a new line`() {
        var lines = UnitReport.add(emptyList(), "12-18 10:00:00", "key VOLUME_UP")
        lines = UnitReport.add(lines, "12-18 10:00:01", "signal com.fyt.boot.ACCON")
        assertEquals(2, lines.size)
    }

    @Test fun `only the latest are kept`() {
        var lines = emptyList<String>()
        for (i in 1..150) lines = UnitReport.add(lines, "12-18 10:00:00", "key $i")
        assertEquals(100, lines.size)
        assertTrue(lines.last().endsWith("key 150"))
    }
}
