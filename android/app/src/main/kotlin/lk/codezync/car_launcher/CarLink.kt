package lk.codezync.car_launcher

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import java.io.Closeable
import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.util.UUID
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * Link to the car over Bluetooth (classic, serial), over Wi-Fi when the
 * address is "tcp:host:port", or over a USB cable when it is "usb:vid:pid".
 *
 * mode "obd":    an ELM327-type OBD-II adapter. Polls standard engine data and,
 *                when a door query is configured, the car's door status.
 * mode "module": a simple DIY door module that sends lines such as
 *                "FL=1 FR=0 RL=0 RR=0 BT=0" (1 = open).
 *
 * Everything is sent to Flutter through [onEvent] as a map.
 */
@SuppressLint("MissingPermission") // checked by MainActivity before connect()
class CarLink(private val context: Context, private val onEvent: (Map<String, Any?>) -> Unit) {

    private val spp: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val main = Handler(Looper.getMainLooper())

    private class Link(val input: InputStream, val output: OutputStream, private val socket: Closeable) :
        Closeable by socket

    private class Request(val command: String, val reply: (String) -> Unit)

    private val console = LinkedBlockingQueue<Request>()

    /** Custom commands for the hybrid battery; empty = standard PID 015B. */
    @Volatile private var hybridQuery: List<String> = emptyList()

    @Volatile private var socket: Closeable? = null
    @Volatile private var thread: Thread? = null

    /**
     * Asked by a connection's own thread: is it still the current one? A
     * shared flag would let the old thread live on when a new connection
     * starts right after it was stopped.
     */
    private val running get() = Thread.currentThread() === thread

    var lastState: Map<String, Any?> = mapOf("state" to "off")
        private set

    fun bondedDevices(): List<Map<String, String>> {
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: return emptyList()
        return adapter.bondedDevices.orEmpty().map {
            mapOf("name" to (it.name ?: it.address), "address" to it.address)
        }.sortedBy { it["name"]!!.lowercase() }
    }

    fun connect(
        address: String,
        mode: String,
        doorQuery: List<String>,
        doorRestore: List<String>,
        hybridQuery: List<String> = emptyList(),
    ) {
        disconnect()
        this.hybridQuery = hybridQuery
        val t = Thread({ loop(address, mode, doorQuery, doorRestore) }, "car-link")
        t.isDaemon = true
        thread = t
        t.start()
    }

    fun disconnect() {
        val old = thread
        thread = null
        try { socket?.close() } catch (_: Exception) {}
        socket = null
        old?.interrupt()
        emit(mapOf("state" to "off"))
    }

    /** Sends a raw command (OBD mode only) and returns the adapter's answer. */
    fun send(command: String, reply: (String) -> Unit) {
        if (lastState["state"] != "connected") {
            reply("Not connected")
            return
        }
        console.add(Request(command) { r -> main.post { reply(r) } })
    }

    private fun emit(m: Map<String, Any?>) {
        if (m.containsKey("state")) lastState = m
        main.post { onEvent(m) }
    }

    // ---------------------------------------------------------------------

    private fun loop(address: String, mode: String, doorQuery: List<String>, doorRestore: List<String>) {
        while (running) {
            var link: Link? = null
            try {
                emit(mapOf("state" to "connecting"))
                val s = open(address)
                link = s
                if (!running) break // switched off while connecting
                socket = s
                if (mode == "module") runModule(s.input)
                else runObd(s.input, s.output, doorQuery, doorRestore)
            } catch (e: Exception) {
                if (!running) break
                emit(mapOf("state" to "error", "error" to (e.message ?: e.javaClass.simpleName)))
            } finally {
                try { link?.close() } catch (_: Exception) {}
                if (running) socket = null
            }
            // Try again a little later (adapter unplugged, car off, ...).
            try { Thread.sleep(8000) } catch (_: InterruptedException) { break }
        }
    }

    private fun open(address: String): Link =
        when {
            address.startsWith("tcp:") -> openWifi(address.removePrefix("tcp:"))
            address.startsWith("usb:") -> openUsb(address.removePrefix("usb:"))
            else -> openBluetooth(address)
        }

    /** The speed that worked last time is tried first. */
    private var usbBaud = 38400
    private var usbAttempt = 0

    /**
     * USB adapters talk at different speeds, and any serial gadget could be
     * plugged in, so it must answer like an ELM327 before it is used.
     */
    private fun openUsb(key: String): Link {
        val port = UsbSerial.open(context, key, usbBaud, usbAttempt++)
        if (running) socket = port
        try {
            for (baud in listOf(usbBaud, 38400, 115200, 9600, 500000).distinct()) {
                if (!running) throw InterruptedException()
                try { port.setBaud(baud) } catch (_: Exception) { continue }
                port.input.poll(100)
                port.output.write("\r".toByteArray()) // ends a half-typed command
                port.input.poll(300)
                Thread.sleep(100)
                while (port.input.available() > 0) port.input.read()
                port.output.write("ATI\r".toByteArray())
                if (isElm(answer(port.input, 1500))) {
                    usbBaud = baud
                    usbAttempt-- // the right one: take it again next time
                    return Link(port.input, port.output, port)
                }
            }
        } catch (e: Exception) {
            port.close()
            throw e
        }
        port.close()
        throw IllegalStateException("This USB device doesn't answer like an OBD adapter")
    }

    private fun answer(input: SerialInput, ms: Long): String {
        val sb = StringBuilder()
        val end = System.currentTimeMillis() + ms
        while (System.currentTimeMillis() < end && !sb.contains('>')) {
            input.poll(100).forEach { sb.append((it.toInt() and 0xFF).toChar()) }
        }
        return sb.toString()
    }

    /**
     * Wi-Fi adapters are a hotspot without internet. Android then prefers
     * mobile data, so the connection is tied to the Wi-Fi network.
     */
    private fun openWifi(hostPort: String): Link {
        val host = hostPort.substringBeforeLast(':')
        val port = hostPort.substringAfterLast(':').toInt()
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        @Suppress("DEPRECATION")
        val wifi = cm.allNetworks.firstOrNull {
            cm.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        }
        val s = Socket()
        if (running) socket = s // lets disconnect() stop a connection attempt
        try {
            wifi?.bindSocket(s)
            s.tcpNoDelay = true
            s.connect(InetSocketAddress(host, port), 6000)
        } catch (e: Exception) {
            try { s.close() } catch (_: Exception) {}
            throw IllegalStateException(
                if (wifi == null) "Not connected to the adapter's Wi-Fi"
                else "No answer from $host:$port"
            )
        }
        return Link(s.getInputStream(), s.getOutputStream(), s)
    }

    private fun openBluetooth(address: String): Link {
        val adapter = BluetoothAdapter.getDefaultAdapter()
            ?: throw IllegalStateException("No Bluetooth on this device")
        if (!adapter.isEnabled) throw IllegalStateException("Bluetooth is off")
        // Only speeds up connecting. Android 12+ refuses it without the scan
        // permission, which the launcher doesn't otherwise need.
        try { adapter.cancelDiscovery() } catch (_: SecurityException) {}
        val device = adapter.getRemoteDevice(address)
        val s = try {
            device.createRfcommSocketToServiceRecord(spp).also { it.connect() }
        } catch (e: Exception) {
            // Many cheap adapters only accept an insecure connection.
            device.createInsecureRfcommSocketToServiceRecord(spp).also { it.connect() }
        }
        return Link(s.inputStream, s.outputStream, s)
    }

    // ---- DIY door module ----------------------------------------------------

    private fun runModule(input: InputStream) {
        emit(mapOf("state" to "connected", "mode" to "module"))
        val line = StringBuilder()
        while (running) {
            val b = input.read()
            if (b < 0) throw IllegalStateException("Module disconnected")
            val c = b.toChar()
            if (c == '\n' || c == '\r') {
                if (line.isNotBlank()) emit(mapOf("doorLine" to line.toString().trim()))
                line.clear()
            } else if (line.length < 200) {
                line.append(c)
            }
        }
    }

    // ---- ELM327 OBD-II adapter -----------------------------------------------

    private fun runObd(
        input: InputStream,
        output: OutputStream,
        doorQuery: List<String>,
        doorRestore: List<String>,
    ) {
        fun cmd(c: String, timeoutMs: Long = 3000) = command(input, output, c, timeoutMs)

        cmd("ATZ", 5000)       // reset
        cmd("ATE0")            // no echo
        cmd("ATL0")            // no line feeds
        cmd("ATS0")            // no spaces
        cmd("ATH0")            // no headers
        cmd("ATSP0")           // automatic protocol
        val probe = cmd("0100", 10000) // first request also finds the protocol
        if (!probe.contains("4100")) {
            throw IllegalStateException(
                if (probe.contains("UNABLETOCONNECT") || probe.contains("NODATA"))
                    "Adapter found, but the car didn't answer (ignition on?)"
                else "Unexpected reply: ${probe.take(40)}"
            )
        }
        val protocol = cmd("ATDPN")
        emit(mapOf("state" to "connected", "mode" to "obd", "protocol" to protocol))

        var tick = 0
        var socMisses = 0
        while (running) {
            // Console commands go first so they feel instant.
            while (true) {
                val r = console.poll() ?: break
                r.reply(cmd(r.command, 6000))
            }
            val data = HashMap<String, Any?>()
            pid(cmd("010C"), "410C", 2)?.let { data["rpm"] = (it[0] * 256 + it[1]) / 4.0 }
            pid(cmd("010D"), "410D", 1)?.let { data["speed"] = it[0].toDouble() }
            // Air flow, for fuel economy. Not every car has a MAF sensor.
            pid(cmd("0110"), "4110", 2)?.let { data["maf"] = (it[0] * 256 + it[1]) / 100.0 }
            if (tick % 15 == 0) {
                // Check-engine light and number of stored fault codes.
                pid(cmd("0101"), "4101", 1)?.let {
                    data["mil"] = it[0] and 0x80 != 0
                    data["dtcCount"] = it[0] and 0x7F
                }
            }
            if (tick % 3 == 0) {
                pid(cmd("0105"), "4105", 1)?.let { data["coolant"] = it[0] - 40.0 }
                pid(cmd("0104"), "4104", 1)?.let { data["load"] = it[0] * 100 / 255.0 }
                volts(cmd("ATRV"))?.let { data["voltage"] = it }
            }
            if (tick % 10 == 0) {
                pid(cmd("012F"), "412F", 1)?.let { data["fuel"] = it[0] * 100 / 255.0 }
                pid(cmd("010F"), "410F", 1)?.let { data["intake"] = it[0] - 40.0 }
            }
            // Hybrid battery charge, every few seconds. Stop asking a car that
            // doesn't know the standard PID, so the rest stays quick.
            if (tick % 5 == 2 && socMisses < 3) {
                if (hybridQuery.isEmpty()) {
                    val soc = pid(cmd("015B"), "415B", 1)
                    if (soc == null) socMisses++ else {
                        socMisses = 0
                        data["soc"] = soc[0] * 100 / 255.0
                    }
                } else {
                    var reply = ""
                    hybridQuery.forEach { reply = cmd(it) }
                    doorRestore.forEach { cmd(it) }
                    data["hybridRaw"] = reply
                }
            }
            if (doorQuery.isNotEmpty()) {
                var reply = ""
                doorQuery.forEach { reply = cmd(it) }
                doorRestore.forEach { cmd(it) }
                data["doorRaw"] = reply
            }
            if (data.isNotEmpty()) emit(data)
            tick++
            try {
                console.poll(400, TimeUnit.MILLISECONDS)?.let { r -> r.reply(cmd(r.command, 6000)) }
            } catch (_: InterruptedException) {
                break
            }
        }
    }

    /** Replies in a row that never came. */
    private var silent = 0

    /** Sends one command and reads until the ">" prompt. Spaces removed. */
    private fun command(input: InputStream, output: OutputStream, c: String, timeoutMs: Long): String {
        // Drop anything left over from a previous reply.
        while (input.available() > 0) input.read()
        output.write((c.trim() + "\r").toByteArray())
        output.flush()
        val sb = StringBuilder()
        val end = System.currentTimeMillis() + timeoutMs
        var done = false
        while (System.currentTimeMillis() < end) {
            if (input.available() > 0) {
                val b = input.read()
                if (b < 0) throw IllegalStateException("Adapter disconnected")
                if (b.toChar() == '>') { done = true; break }
                sb.append(b.toChar())
            } else {
                Thread.sleep(10)
            }
        }
        if (!running) throw InterruptedException()
        // A Wi-Fi adapter that lost power doesn't close the connection.
        silent = if (done || sb.isNotEmpty()) 0 else silent + 1
        if (silent >= 3) {
            silent = 0
            throw IllegalStateException("The adapter stopped answering")
        }
        return sb.toString()
            .replace("SEARCHING...", "")
            .replace(" ", "")
            .replace("\r", "\n")
            .trim()
    }

    /** Data bytes after [prefix] (e.g. "410C"), or null for NO DATA etc. */
    private fun pid(reply: String, prefix: String, count: Int): IntArray? {
        val line = reply.lines().firstOrNull { it.startsWith(prefix) } ?: return null
        val hex = line.substring(prefix.length)
        if (hex.length < count * 2) return null
        return try {
            IntArray(count) { hex.substring(it * 2, it * 2 + 2).toInt(16) }
        } catch (_: NumberFormatException) {
            null
        }
    }

    companion object {
        /** A readable answer that ends in the ELM327's ">" prompt. */
        fun isElm(reply: String): Boolean {
            val text = reply.replace("\u0000", "")
            return text.trim().length > 1 && text.contains('>') &&
                text.all { it in ' '..'~' || it == '\r' || it == '\n' }
        }
    }

    private fun volts(reply: String): Double? =
        Regex("""(\d+(\.\d+)?)V""").find(reply)?.groupValues?.get(1)?.toDoubleOrNull()
}
