package lk.codezync.car_launcher

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager

/**
 * Floating speed bubble shown on top of other apps (Maps, YouTube...) while
 * the launcher itself is not on screen. Gets speed from GPS on its own so it
 * keeps working in the background.
 */
class OverlayService : Service(), LocationListener {

    companion object {
        private const val CHANNEL = "overlay"
        private const val NOTE_ID = 8
        var running = false
            private set
        private var instance: OverlayService? = null

        /** The launcher is on screen: hide the bubble (it has its own dial). */
        var launcherVisible = false
            set(v) {
                field = v
                instance?.updateVisibility()
            }

        fun canDraw(ctx: Context) = Settings.canDrawOverlays(ctx)

        fun start(ctx: Context, limit: Int, color: Int, size: Int, miles: Boolean, factor: Double) {
            val i = Intent(ctx, OverlayService::class.java)
                .putExtra("limit", limit).putExtra("color", color).putExtra("size", size)
                .putExtra("miles", miles).putExtra("factor", factor)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        fun stop(ctx: Context) = ctx.stopService(Intent(ctx, OverlayService::class.java))
    }

    private lateinit var wm: WindowManager
    private var bubble: Bubble? = null
    private var params: WindowManager.LayoutParams? = null
    private var limit = 0 // km/h
    private var miles = false
    private var factor = 1.0 // raises the GPS speed to match the car's meter
    private var color = Color.parseColor("#FF7A1A")
    private var sizePx = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        running = true
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
    }

    @SuppressLint("MissingPermission")
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        foreground()
        limit = intent?.getIntExtra("limit", 0) ?: 0
        miles = intent?.getBooleanExtra("miles", false) ?: false
        factor = intent?.getDoubleExtra("factor", 1.0) ?: 1.0
        color = intent?.getIntExtra("color", color) ?: color
        val dp = intent?.getIntExtra("size", 96) ?: 96
        sizePx = (dp * resources.displayMetrics.density).toInt()
        if (!Settings.canDrawOverlays(this)) {
            stopSelf(); return START_NOT_STICKY
        }
        if (bubble == null) addBubble() else {
            params?.let { it.width = sizePx; it.height = sizePx; wm.updateViewLayout(bubble, it) }
            bubble?.invalidate()
        }
        try {
            val lm = getSystemService(LOCATION_SERVICE) as LocationManager
            lm.removeUpdates(this)
            lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this)
        } catch (_: Exception) {
        }
        updateVisibility()
        return START_STICKY
    }

    private fun addBubble() {
        val b = Bubble(this)
        val type = if (Build.VERSION.SDK_INT >= 26)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE
        val p = WindowManager.LayoutParams(
            sizePx, sizePx, type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            val prefs = getSharedPreferences("overlay", MODE_PRIVATE)
            x = prefs.getInt("x", 40)
            y = prefs.getInt("y", 200)
        }
        wm.addView(b, p)
        bubble = b
        params = p
    }

    fun updateVisibility() {
        bubble?.visibility = if (launcherVisible) View.GONE else View.VISIBLE
    }

    override fun onLocationChanged(location: Location) {
        val kmh = if (location.hasSpeed()) location.speed * 3.6f else 0f
        bubble?.setSpeed(if (kmh < 1.5f) 0 else Math.round(kmh * factor).toInt())
    }

    @Deprecated("Deprecated in Java")
    override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) {}
    override fun onProviderEnabled(provider: String) {}
    override fun onProviderDisabled(provider: String) {}

    override fun onDestroy() {
        try { (getSystemService(LOCATION_SERVICE) as LocationManager).removeUpdates(this) } catch (_: Exception) {}
        bubble?.let { try { wm.removeView(it) } catch (_: Exception) {} }
        bubble = null
        running = false
        instance = null
        super.onDestroy()
    }

    private fun foreground() {
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Floating speed", NotificationManager.IMPORTANCE_MIN)
            )
        }
        val open = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        val note = b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Floating speed is on")
            .setContentIntent(open)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTE_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        } else {
            startForeground(NOTE_ID, note)
        }
    }

    /** Round speed bubble; drag to move, the place is remembered. */
    @SuppressLint("ViewConstructor")
    private inner class Bubble(ctx: Context) : View(ctx) {
        private var speed = 0
        private val bg = Paint(Paint.ANTI_ALIAS_FLAG)
        private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
        private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textAlign = Paint.Align.CENTER
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        private var downX = 0f
        private var downY = 0f
        private var startX = 0
        private var startY = 0

        fun setSpeed(v: Int) {
            if (v != speed) { speed = v; invalidate() }
        }

        override fun onDraw(c: Canvas) {
            val w = width.toFloat()
            val over = limit in 1 until speed
            bg.color = if (over) Color.parseColor("#E53935") else Color.parseColor("#E6101418")
            ring.color = if (over) Color.WHITE else color
            ring.strokeWidth = w * 0.06f
            c.drawCircle(w / 2, w / 2, w / 2 - ring.strokeWidth, bg)
            c.drawCircle(w / 2, w / 2, w / 2 - ring.strokeWidth, ring)
            text.textSize = w * 0.36f
            c.drawText("${if (miles) Math.round(speed / 1.609344) else speed}", w / 2, w * 0.56f, text)
            text.textSize = w * 0.13f
            c.drawText(if (miles) "mph" else "km/h", w / 2, w * 0.76f, text)
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouchEvent(e: MotionEvent): Boolean {
            val p = params ?: return false
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    downX = e.rawX; downY = e.rawY; startX = p.x; startY = p.y
                }
                MotionEvent.ACTION_MOVE -> {
                    p.x = startX + (e.rawX - downX).toInt()
                    p.y = startY + (e.rawY - downY).toInt()
                    wm.updateViewLayout(this, p)
                }
                MotionEvent.ACTION_UP -> {
                    getSharedPreferences("overlay", MODE_PRIVATE).edit()
                        .putInt("x", p.x).putInt("y", p.y).apply()
                    // A tap (no drag) brings the launcher back.
                    if (Math.abs(e.rawX - downX) < 12 && Math.abs(e.rawY - downY) < 12) {
                        startActivity(
                            Intent(context, MainActivity::class.java)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                    }
                }
            }
            return true
        }
    }
}
