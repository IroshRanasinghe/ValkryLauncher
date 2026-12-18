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

    @Test fun `sleep in the same boot is what was added since`() =
        assertEquals(2 * min, CarStartCheck.sleptSince(before.copy(slept = 3 * min), Moment(5, 70 * min, 5 * min)))

    @Test fun `after a new boot sleep counts from the boot, never below nothing`() =
        // From the problem report: boot 22 to 23, the old boot had slept for 24 h.
        assertEquals(0L, CarStartCheck.sleptSince(Moment(22, 100_398_000, 88_488_000), Moment(23, 104_000, 0)))

    @Test fun `a boot without a boot count is still seen by the clock going back`() =
        assertEquals(min, CarStartCheck.sleptSince(Moment(-1, 600 * min, 500 * min), Moment(-1, 5 * min, min)))

    @Test fun `the first check counts from the boot`() =
        assertEquals(min, CarStartCheck.sleptSince(null, Moment(1, 5 * min, min)))

    @Test fun `screen off in this boot is how long ago it went off`() =
        assertEquals(14 * min, CarStartCheck.screenOffFor(61 * min, 5, Moment(5, 75 * min, 0)))

    @Test fun `screen off before a reboot is not known`() =
        assertEquals(null, CarStartCheck.screenOffFor(61 * min, 5, Moment(6, 75 * min, 0)))

    @Test fun `screen off later than now on the clock is from an old boot`() =
        assertEquals(null, CarStartCheck.screenOffFor(61 * min, -1, Moment(-1, 2 * min, 0)))

    @Test fun `screen off saved before the boot was kept with it is not known`() =
        assertEquals(null, CarStartCheck.screenOffFor(61 * min, null, Moment(5, 75 * min, 0)))

    @Test fun `no screen off is none`() =
        assertEquals(null, CarStartCheck.screenOffFor(0, 5, Moment(5, 75 * min, 0)))
}
