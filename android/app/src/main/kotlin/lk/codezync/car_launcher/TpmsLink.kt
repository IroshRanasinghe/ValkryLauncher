package lk.codezync.car_launcher

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid

/**
 * Tyre-pressure sensors. Only passes on what they send; Flutter works out the
 * pressures (tpms.dart).
 *
 * Bluetooth: cap sensors broadcast now and then, no pairing.
 * USB: a receiver with a serial chip sends a frame per wheel every 2 s.
 */
class TpmsLink(private val context: Context, private val onEvent: (Map<String, Any?>) -> Unit) {

    private val main = Handler(Looper.getMainLooper())

    private fun state(s: String, error: String? = null) {
        main.post { onEvent(mapOf("state" to s, "error" to error)) }
    }

    fun start(source: String, device: String?) {
        stop()
        when (source) {
            "bluetooth" -> { scanning = true; startScan() }
            "usb" -> startUsb(device ?: return)
        }
    }

    fun stop() {
        stopBluetooth()
        stopUsb()
    }

    // ---- Bluetooth ----------------------------------------------------------

    private var scanning = false
    private var callback: ScanCallback? = null
    private val rescan = Runnable { stopScan(); startScan() }

    // Service numbers the sensors advertise (see tpms.dart).
    private val services = listOf(
        "fbb0", "27a5", "abb0", "aab0", "adb0", "dfb0", "acb0", "aeb0", "fa00",
    )

    @SuppressLint("MissingPermission") // a missing one is reported below
    private fun startScan() {
        if (!scanning) return
        main.removeCallbacks(rescan)
        val adapter = (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val scanner = adapter?.bluetoothLeScanner
        if (adapter == null || scanner == null) {
            state("error", if (adapter == null) "No Bluetooth on this device" else "Bluetooth is off")
            main.postDelayed(rescan, 15_000)
            return
        }
        val filters = services.map {
            ScanFilter.Builder()
                .setServiceUuid(ParcelUuid.fromString("0000$it-0000-1000-8000-00805f9b34fb"))
                .build()
        } + ScanFilter.Builder().setManufacturerData(0x0100, byteArrayOf()).build()
        val cb = object : ScanCallback() {
            override fun onScanResult(type: Int, r: ScanResult) = advert(r)
            override fun onBatchScanResults(results: List<ScanResult>) = results.forEach(::advert)
            override fun onScanFailed(code: Int) = state("error", "Bluetooth scan failed ($code)")
        }
        try {
            scanner.startScan(
                filters,
                ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_BALANCED).build(),
                cb,
            )
            callback = cb
            state("connected")
        } catch (_: SecurityException) {
            state("error", "Bluetooth permission is off")
        } catch (e: Exception) {
            state("error", e.message ?: "Bluetooth scan failed")
        }
        // Android slows a scan down for good after a while; a new one isn't.
        main.postDelayed(rescan, 8 * 60_000L)
    }

    private fun advert(r: ScanResult) {
        if (!scanning) return
        val rec = r.scanRecord ?: return
        val mfr = rec.manufacturerSpecificData ?: return
        for (i in 0 until mfr.size()) {
            onEvent(
                mapOf(
                    "address" to r.device.address,
                    "name" to rec.deviceName,
                    "rssi" to r.rssi,
                    "services" to rec.serviceUuids.orEmpty().map { it.uuid.toString().substring(4, 8) },
                    "company" to mfr.keyAt(i),
                    "data" to mfr.valueAt(i),
                )
            )
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopScan() {
        val cb = callback ?: return
        callback = null
        try {
            (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)
                ?.adapter?.bluetoothLeScanner?.stopScan(cb)
        } catch (_: Exception) {}
    }

    private fun stopBluetooth() {
        scanning = false
        main.removeCallbacks(rescan)
        stopScan()
    }

    // ---- USB receiver ---------------------------------------------------------

    private var usb: UsbReader? = null

    private fun startUsb(device: String) {
        usb = UsbReader(device).apply { isDaemon = true; start() }
    }

    private fun stopUsb() {
        usb?.end()
        usb = null
    }

    /** Sends bytes to the USB receiver, e.g. "learn the front left sensor". */
    fun send(bytes: ByteArray): Boolean = usb?.send(bytes) ?: false

    private inner class UsbReader(private val device: String) : Thread("tpms-usb") {
        @Volatile private var on = true
        @Volatile private var port: UsbSerial.Port? = null

        fun end() {
            on = false
            interrupt()
            port?.close()
        }

        fun send(bytes: ByteArray): Boolean {
            val p = port ?: return false
            // Off the main thread; the receiver takes 60 ms per command.
            Thread({ try { p.output.write(bytes) } catch (_: Exception) {} }, "tpms-send").start()
            return true
        }

        private fun report(s: String, error: String? = null) { if (on) state(s, error) }

        override fun run() {
            var attempt = 0
            while (on) {
                report("connecting")
                try {
                    val p = UsbSerial.open(context, device, 19200, attempt)
                    port = p
                    if (!on) break
                    read(p)
                } catch (_: InterruptedException) {
                    break
                } catch (e: Exception) {
                    report("error", e.message ?: e.javaClass.simpleName)
                } finally {
                    port?.close()
                    port = null
                }
                attempt++
                try { sleep(8000) } catch (_: InterruptedException) { break }
            }
            port?.close()
        }

        private fun read(p: UsbSerial.Port) {
            var heard = false
            val opened = System.currentTimeMillis()
            var greeted = 0L
            while (on) {
                val now = System.currentTimeMillis()
                // Some receivers only talk once they've been greeted.
                if (now - greeted > if (heard) 60_000 else 5_000) {
                    p.output.write(HELLO)
                    greeted = now
                }
                val bytes = p.input.poll(1000)
                if (bytes.isNotEmpty()) {
                    if (!heard && looksRight(bytes)) {
                        heard = true
                        report("connected")
                    }
                    main.post { if (on) onEvent(mapOf("usb" to bytes)) }
                }
                if (!heard && now - opened > 20_000) {
                    throw IllegalStateException("No tyre data from this USB device")
                }
            }
        }

        private fun looksRight(b: ByteArray) =
            (0 until b.size - 1).any { b[it] == 0x55.toByte() && b[it + 1] == 0xAA.toByte() }
    }

    companion object {
        private val HELLO = byteArrayOf(0x55, 0xAA.toByte(), 0x06, 0x19, 0x00, 0xE0.toByte())

        /** What Android wants before sensors can be heard. */
        val permissions: Array<String> =
            if (Build.VERSION.SDK_INT >= 31) arrayOf(Manifest.permission.BLUETOOTH_SCAN)
            else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
    }
}
