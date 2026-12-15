package lk.codezync.car_launcher

import android.annotation.SuppressLint
import android.content.Context
import android.location.GnssStatus
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * "car_launcher/gnss": every satellite the head unit's GPS hears, with its
 * signal strength and whether it is used for the position, plus the time to
 * the first position. Arguments "restart" clears the GPS's saved aiding data
 * first, which often helps a receiver that is stuck without a position.
 */
class GnssStream(private val ctx: Context) : EventChannel.StreamHandler {
    private val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var callback: Any? = null
    private var firstFixMs: Int? = null
    private var restarts = 0
    private var lastAccuracy: Float? = null
    private var lastFixAt = 0L

    private val listener = object : LocationListener {
        override fun onLocationChanged(l: Location) {
            lastAccuracy = if (l.hasAccuracy()) l.accuracy else null
            lastFixAt = System.currentTimeMillis()
        }
        @Deprecated("Deprecated in Java")
        override fun onStatusChanged(p: String?, s: Int, e: Bundle?) {}
        override fun onProviderEnabled(p: String) {}
        override fun onProviderDisabled(p: String) {}
    }

    @SuppressLint("MissingPermission")
    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        if (arguments == "restart") {
            try {
                lm.sendExtraCommand(LocationManager.GPS_PROVIDER, "delete_aiding_data", null)
            } catch (_: Exception) {}
            restarts++
            firstFixMs = null
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            events.success(mapOf("supported" to false))
            return
        }
        try {
            lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, listener, Looper.getMainLooper())
            val cb = object : GnssStatus.Callback() {
                override fun onFirstFix(ttffMillis: Int) {
                    firstFixMs = ttffMillis
                }
                override fun onSatelliteStatusChanged(status: GnssStatus) {
                    val sats = ArrayList<Map<String, Any>>()
                    for (i in 0 until status.satelliteCount) {
                        sats.add(mapOf(
                            "id" to status.getSvid(i),
                            "system" to status.getConstellationType(i),
                            "cn0" to status.getCn0DbHz(i).toDouble(),
                            "used" to status.usedInFix(i),
                        ))
                    }
                    sink?.success(mapOf(
                        "supported" to true,
                        "enabled" to lm.isProviderEnabled(LocationManager.GPS_PROVIDER),
                        "satellites" to sats,
                        "firstFixMs" to firstFixMs,
                        "accuracy" to lastAccuracy?.toDouble(),
                        "fixAgeMs" to if (lastFixAt == 0L) null else System.currentTimeMillis() - lastFixAt,
                        "restarts" to restarts,
                    ))
                }
            }
            lm.registerGnssStatusCallback(cb, main)
            callback = cb
            events.success(mapOf(
                "supported" to true,
                "enabled" to lm.isProviderEnabled(LocationManager.GPS_PROVIDER),
                "satellites" to emptyList<Any>(),
                "restarts" to restarts,
            ))
        } catch (e: SecurityException) {
            events.success(mapOf("supported" to true, "permission" to false))
        }
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            (callback as? GnssStatus.Callback)?.let { lm.unregisterGnssStatusCallback(it) }
        }
        callback = null
        lm.removeUpdates(listener)
    }
}
