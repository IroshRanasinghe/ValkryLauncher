package lk.codezync.car_launcher

import android.app.Activity
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Method channel "car_launcher/sense": USB devices, tyre-pressure sensors and
 * the head unit's headlight signal. Tyre readings arrive on
 * "car_launcher/tyres".
 */
class SenseChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val extra: ExtraChannel,
) {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val context = activity.applicationContext
    private var sink: EventChannel.EventSink? = null
    private val tpms = TpmsLink(context) { sink?.success(it) }
    private val signals = UnitSignals(activity)

    init {
        MethodChannel(messenger, "car_launcher/sense").setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("failed", e.message, null)
            }
        }
        EventChannel(messenger, "car_launcher/tyres").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events }
            override fun onCancel(arguments: Any?) { sink = null }
        })
    }

    private fun mayScan() = TpmsLink.permissions.all {
        activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "usbDevices" -> result.success(UsbSerial.devices(context))
            "usbAskAgain" -> {
                UsbSerial.askAgain()
                result.success(true)
            }
            "usbRemember" -> {
                UsbSerial.rememberDevices(context, call.argument<Boolean>("on") == true)
                result.success(true)
            }
            "tyrePermission" -> extra.requestPermissions(TpmsLink.permissions) { result.success(mayScan()) }
            "tyreStart" -> {
                tpms.start(call.argument<String>("source")!!, call.argument<String>("device"))
                result.success(true)
            }
            "tyreStop" -> {
                tpms.stop()
                result.success(true)
            }
            "tyreSend" -> result.success(tpms.send(call.argument<ByteArray>("bytes")!!))
            "signals" -> io.execute {
                val all = signals.all()
                main.post { result.success(all) }
            }
            "signal" -> io.execute {
                val v = signals.one(call.argument<String>("key")!!)
                main.post { result.success(v) }
            }
            else -> result.notImplemented()
        }
    }

    fun stop() {
        tpms.stop()
        sink = null
        io.shutdown()
    }
}
