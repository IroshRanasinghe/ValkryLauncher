package lk.codezync.car_launcher

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel

/**
 * "car_launcher/sensors": compass heading and acceleration (for the G-force
 * meter), about 10 times a second. Head units without these sensors simply
 * send nothing and the app falls back to GPS.
 */
class SensorStream(ctx: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null
    private val rot = FloatArray(9)
    private val orient = FloatArray(3)
    private var azimuth: Double? = null
    private var ax = 0f
    private var ay = 0f
    private var az = 0f
    private val gravity = FloatArray(3)
    private var linear = false
    private var yaw = 0.0
    private var lastSent = 0L

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_UI)
        }
        val lin = sm.getDefaultSensor(Sensor.TYPE_LINEAR_ACCELERATION)
        linear = lin != null
        (lin ?: sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER))?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }
        // Raw accelerometer too, for the gravity direction used by the yaw rate.
        if (lin != null) sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }
        sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }
        events.success(
            mapOf(
                "hasCompass" to (sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null),
                "hasAccel" to (lin != null || sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null),
                "hasGyro" to (sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE) != null),
            )
        )
    }

    override fun onCancel(arguments: Any?) {
        sm.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(e: SensorEvent) {
        when (e.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                SensorManager.getRotationMatrixFromVector(rot, e.values)
                SensorManager.getOrientation(rot, orient)
                azimuth = (Math.toDegrees(orient[0].toDouble()) + 360) % 360
            }
            Sensor.TYPE_LINEAR_ACCELERATION -> {
                ax = e.values[0]; ay = e.values[1]; az = e.values[2]
            }
            Sensor.TYPE_ACCELEROMETER -> {
                // Remove gravity with a simple low-pass filter.
                for (i in 0..2) gravity[i] = 0.9f * gravity[i] + 0.1f * e.values[i]
                if (!linear) {
                    ax = e.values[0] - gravity[0]; ay = e.values[1] - gravity[1]; az = e.values[2] - gravity[2]
                }
            }
            Sensor.TYPE_GYROSCOPE -> {
                // Turn rate about the vertical (gravity) axis, rad/s,
                // positive = turning left (counter-clockwise seen from above).
                val gn = Math.sqrt((gravity[0] * gravity[0] + gravity[1] * gravity[1] + gravity[2] * gravity[2]).toDouble())
                if (gn > 1.0) {
                    val w = (e.values[0] * gravity[0] + e.values[1] * gravity[1] + e.values[2] * gravity[2]) / gn
                    yaw = 0.8 * yaw + 0.2 * w
                }
            }
        }
        val now = SystemClock.elapsedRealtime()
        if (now - lastSent < 100) return
        lastSent = now
        val g = SensorManager.GRAVITY_EARTH
        sink?.success(
            mapOf(
                "azimuth" to azimuth,
                // Screen x = sideways, screen z = forward/back for an upright
                // head unit screen.
                "gx" to (ax / g).toDouble(),
                "gy" to (az / g).toDouble(),
                "yaw" to yaw,
            )
        )
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
}
