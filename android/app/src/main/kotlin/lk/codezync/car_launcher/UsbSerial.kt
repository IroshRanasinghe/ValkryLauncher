package lk.codezync.car_launcher

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Bundle
import com.hoho.android.usbserial.driver.UsbSerialPort
import com.hoho.android.usbserial.driver.UsbSerialProber
import com.hoho.android.usbserial.util.SerialInputOutputManager
import java.io.Closeable
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * USB devices with a serial chip (FTDI, CP210x, PL2303, CH34x or a standard
 * CDC port): OBD cables and tyre-pressure receivers.
 *
 * A device is named by its "vid:pid". Two different gadgets can carry the same
 * chip, so each open() takes the next matching one that isn't in use.
 */
object UsbSerial {

    /** deviceName of every port that is open now. */
    private val inUse = HashSet<String>()

    /** Devices whose permission was already asked for, so it's asked once. */
    private val asked = HashSet<String>()

    private fun manager(context: Context) =
        context.getSystemService(Context.USB_SERVICE) as UsbManager

    fun key(d: UsbDevice) = "%04x:%04x".format(d.vendorId, d.productId)

    private fun driverFor(d: UsbDevice) = try {
        UsbSerialProber.getDefaultProber().probeDevice(d)
    } catch (_: Exception) {
        null
    }

    private fun matching(context: Context, key: String): List<UsbDevice> =
        manager(context).deviceList.values
            .filter { key(it) == key && driverFor(it) != null }
            .sortedBy { it.deviceName }

    fun devices(context: Context): List<Map<String, String>> =
        manager(context).deviceList.values.mapNotNull { d ->
            val driver = driverFor(d) ?: return@mapNotNull null
            val chip = driver.javaClass.simpleName
                .removeSuffix("SerialDriver").ifEmpty { "Serial" }
            mapOf(
                "address" to key(d),
                "name" to (d.productName?.trim()?.ifEmpty { null } ?: "USB device"),
                "chip" to chip,
            )
        }.distinctBy { it["address"] }

    /**
     * Lets Android open the launcher's (invisible) USB screen when a serial
     * device is plugged in. That is how "always allow" is remembered after the
     * car was off. Off until somebody picks a USB device, so nobody else sees
     * a question about it.
     */
    fun rememberDevices(context: Context, on: Boolean) {
        context.packageManager.setComponentEnabledSetting(
            ComponentName(context, UsbAttachedActivity::class.java),
            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else PackageManager.COMPONENT_ENABLED_STATE_DEFAULT,
            PackageManager.DONT_KILL_APP,
        )
    }

    /** Ask again next time, e.g. after "Reconnect". */
    @Synchronized
    fun askAgain() = asked.clear()

    /** Waits (not on the main thread) for the user's answer. */
    private fun permitted(context: Context, device: UsbDevice): Boolean {
        val usb = manager(context)
        if (usb.hasPermission(device)) return true
        synchronized(this) { if (!asked.add(device.deviceName)) return false }
        val action = "${context.packageName}.USB_PERMISSION"
        val answered = CountDownLatch(1)
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) = answered.countDown()
        }
        val filter = IntentFilter(action)
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            context.registerReceiver(receiver, filter)
        }
        try {
            // Android adds the answer to the intent, so it must be mutable.
            val flags = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
            usb.requestPermission(
                device,
                PendingIntent.getBroadcast(
                    context, 0, Intent(action).setPackage(context.packageName), flags,
                ),
            )
            answered.await(60, TimeUnit.SECONDS)
        } catch (e: InterruptedException) {
            synchronized(this) { asked.remove(device.deviceName) }
            throw e
        } finally {
            context.unregisterReceiver(receiver)
        }
        return usb.hasPermission(device)
    }

    /**
     * Opens the device named [key]. [attempt] goes up after each failure, so a
     * second gadget with the same chip gets its turn.
     */
    fun open(context: Context, key: String, baud: Int, attempt: Int): Port {
        val all = matching(context, key)
        if (all.isEmpty()) throw IOException("The USB device isn't plugged in")
        val free = synchronized(this) { all.filter { it.deviceName !in inUse } }
        if (free.isEmpty()) throw IOException("The USB device is already in use")
        val device = free[attempt.mod(free.size)]
        if (!permitted(context, device)) {
            throw IOException("USB permission is off. Tap Reconnect and allow it.")
        }
        synchronized(this) {
            if (!inUse.add(device.deviceName)) throw IOException("The USB device is already in use")
        }
        try {
            val driver = driverFor(device) ?: throw IOException("Unknown USB chip")
            val connection = manager(context).openDevice(device)
                ?: throw IOException("Couldn't open the USB device")
            val port = driver.ports.first()
            try {
                port.open(connection)
                port.setParameters(baud, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)
                // Some adapters stay silent until these lines are up; some
                // chips don't have them.
                try { port.dtr = true } catch (_: Exception) {}
                try { port.rts = true } catch (_: Exception) {}
            } catch (e: Exception) {
                try { port.close() } catch (_: Exception) {}
                try { connection.close() } catch (_: Exception) {}
                throw e
            }
            return Port(port, device.deviceName)
        } catch (e: Exception) {
            release(device.deviceName)
            throw e
        }
    }

    @Synchronized
    private fun release(name: String) {
        inUse.remove(name)
    }

    /** An open port, read and written like a Bluetooth socket. */
    class Port(private val port: UsbSerialPort, private val name: String) : Closeable {
        val input = SerialInput()
        private val reader = SerialInputOutputManager(port, input).apply { start() }

        val output: OutputStream = object : OutputStream() {
            override fun write(b: Int) = write(byteArrayOf(b.toByte()))
            override fun write(b: ByteArray) = port.write(b, 2000)
            override fun write(b: ByteArray, off: Int, len: Int) =
                write(b.copyOfRange(off, off + len))
        }

        fun setBaud(baud: Int) =
            port.setParameters(baud, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)

        private var closed = false

        override fun close() {
            synchronized(this) {
                if (closed) return
                closed = true
            }
            input.end(IOException("Closed"))
            try { reader.listener = null; reader.stop() } catch (_: Exception) {}
            try { port.close() } catch (_: Exception) {}
            release(name)
        }
    }
}

/** Bytes as they arrive from a serial port; fails once it's unplugged. */
class SerialInput : InputStream(), SerialInputOutputManager.Listener {
    private val lock = Object()
    private val data = ArrayDeque<Byte>()
    private var error: Exception? = null

    override fun onNewData(bytes: ByteArray) = synchronized(lock) {
        // Nobody reading: keep the newest only.
        while (data.size > 16_384) data.removeFirst()
        for (b in bytes) data.addLast(b)
        lock.notifyAll()
    }

    override fun onRunError(e: Exception) = end(IOException("The USB device was unplugged", e))

    fun end(e: Exception) = synchronized(lock) {
        if (error == null) error = e
        lock.notifyAll()
    }

    override fun available(): Int = synchronized(lock) {
        if (data.isEmpty()) error?.let { throw it }
        data.size
    }

    override fun read(): Int = synchronized(lock) {
        while (data.isEmpty()) {
            error?.let { throw it }
            lock.wait()
        }
        data.removeFirst().toInt() and 0xFF
    }

    /** Whatever arrived within [ms] (empty when nothing did). */
    fun poll(ms: Long): ByteArray = synchronized(lock) {
        if (data.isEmpty()) {
            error?.let { throw it }
            lock.wait(ms)
        }
        if (data.isEmpty()) error?.let { throw it }
        data.toByteArray().also { data.clear() }
    }
}

/**
 * Nothing to see: Android starts this when a USB serial device is plugged in,
 * which gives the launcher permission to use it. See [UsbSerial.rememberDevices].
 */
class UsbAttachedActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        finish()
    }
}
