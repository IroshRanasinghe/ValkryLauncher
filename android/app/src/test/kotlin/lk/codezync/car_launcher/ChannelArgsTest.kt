package lk.codezync.car_launcher

import io.flutter.plugin.common.MethodCall
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ChannelArgsTest {
    // Flutter's StandardMessageCodec decodes a Dart int as an Integer when it
    // fits in 32 bits, and as a Long when it doesn't.
    private fun call(vararg args: Pair<String, Any?>) = MethodCall("m", hashMapOf(*args))

    @Test
    fun `an int sent as a Long still reads as an Int`() {
        assertEquals(0xFFFF7A1A.toInt(), call("color" to 0xFFFF7A1AL).intArg("color"))
        assertEquals(42, call("index" to 42L).intArg("index"))
    }

    @Test
    fun `an int sent as an Integer reads the same`() {
        assertEquals(7, call("value" to 7).intArg("value"))
    }

    @Test
    fun `a big time in milliseconds keeps every digit`() {
        val ms = 3_000_000_000L
        assertEquals(ms, call("position" to ms).longArg("position"))
        assertEquals(1500L, call("position" to 1500).longArg("position"))
    }

    @Test
    fun `a whole number sent where a decimal is expected still reads`() {
        assertEquals(1.0, call("factor" to 1).doubleArg("factor")!!, 0.0)
        assertEquals(0.8, call("volume" to 0.8).doubleArg("volume")!!, 0.0)
    }

    @Test
    fun `a list mixing Integers and Longs reads as Ints`() {
        assertEquals(listOf(-300, 0, 600), call("levels" to listOf(-300, 0L, 600)).intListArg("levels"))
    }

    @Test
    fun `missing or not a number gives nothing`() {
        assertNull(call().intArg("index"))
        assertNull(call("index" to "3").intArg("index"))
        assertNull(call().longArg("position"))
        assertNull(call().doubleArg("lat"))
        assertNull(call().intListArg("levels"))
    }
}
