package lk.codezync.car_launcher

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ColourArgTest {
    @Test
    fun `an opaque colour arrives as a Long and still reads`() {
        // Flutter sends any int above 2^31 - 1 as a Long: every opaque ARGB colour.
        assertEquals(0xFFFF7A1A.toInt(), colourArg(0xFFFF7A1AL))
    }

    @Test
    fun `a see-through colour arrives as an Int and reads the same`() {
        assertEquals(0x40112233, colourArg(0x40112233))
    }

    @Test
    fun `nothing sent gives nothing`() {
        assertNull(colourArg(null))
    }
}
