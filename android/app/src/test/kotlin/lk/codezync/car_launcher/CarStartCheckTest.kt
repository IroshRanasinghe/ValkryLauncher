package lk.codezync.car_launcher

import lk.codezync.car_launcher.CarStartCheck.Kind
import lk.codezync.car_launcher.CarStartCheck.Moment
import org.junit.Assert.assertEquals
import org.junit.Test

class CarStartCheckTest {
    private val min = 60_000L
    private val before = Moment(boot = 5, elapsed = 60 * min, slept = 0)

    private fun kind(last: Moment?, now: Moment, screenOffAt: Long = 0) =
        CarStartCheck.kindOf(last, now, screenOffAt)

    @Test fun `first run just after boot is a start`() =
        assertEquals(Kind.START, kind(null, Moment(1, min, 0)))

    @Test fun `first run long after boot is not`() =
        assertEquals(Kind.NONE, kind(null, Moment(1, 30 * min, 0)))

    @Test fun `a new boot is a start however slow it was`() =
        assertEquals(Kind.START, kind(before, Moment(6, 5 * min, 0)))

    @Test fun `a new boot is seen without a boot count`() =
        assertEquals(Kind.START, kind(before.copy(boot = -1), Moment(-1, 5 * min, 0)))

    @Test fun `restarting the app in the same boot is not a start`() =
        assertEquals(Kind.NONE, kind(Moment(5, min, 0), Moment(5, 2 * min, 0)))

    @Test fun `killed and opened again while driving is not a start`() =
        assertEquals(Kind.NONE, kind(before, Moment(5, 120 * min, 0)))

    @Test fun `a long sleep is a start without any screen-off message`() =
        assertEquals(Kind.START, kind(before, Moment(5, 600 * min, 500 * min)))

    @Test fun `a short sleep only wakes`() =
        assertEquals(Kind.WAKE, kind(before, Moment(5, 63 * min, 2 * min)))

    @Test fun `a moment of sleep is nothing`() =
        assertEquals(Kind.NONE, kind(before, Moment(5, 61 * min, 5_000)))

    @Test fun `screen off for long without sleeping is a start`() =
        assertEquals(Kind.START, kind(before, Moment(5, 75 * min, 0), screenOffAt = 61 * min))

    @Test fun `screen off for a little without sleeping is nothing`() =
        assertEquals(Kind.NONE, kind(before, Moment(5, 65 * min, 0), screenOffAt = 61 * min))
}
