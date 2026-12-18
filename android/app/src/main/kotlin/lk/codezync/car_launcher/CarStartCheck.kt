package lk.codezync.car_launcher

import android.content.Context
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Tells when the car was started. A head unit then either boots or wakes from
 * sleep, and many close their apps as they go to sleep. So what is known is
 * kept on the unit, and compared each time the launcher comes to the front.
 */
class CarStartCheck(private val context: Context) {

    /** WAKE: a short stop, too short to count as a new drive. */
    enum class Kind { NONE, WAKE, START }

    /** [slept] is how long the unit has been in deep sleep since it booted. */
    data class Moment(val boot: Int, val elapsed: Long, val slept: Long)

    private val prefs = context.getSharedPreferences("carStart", Context.MODE_PRIVATE)

    private fun now(): Moment {
        val elapsed = SystemClock.elapsedRealtime()
        return Moment(
            Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1),
            elapsed,
            elapsed - SystemClock.uptimeMillis(),
        )
    }

    private fun last() = if (!prefs.contains("elapsed")) null else
        Moment(prefs.getInt("boot", -1), prefs.getLong("elapsed", 0), prefs.getLong("slept", 0))

    fun screenOff() {
        prefs.edit()
            .putLong("screenOffAt", SystemClock.elapsedRealtime())
            .putInt("screenOffBoot", now().boot)
            .apply()
    }

    /** What happened since the last check. Each start is told only once. */
    fun check(): Kind {
        // Not yet: the driver would miss it.
        val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        if (!power.isInteractive) return Kind.NONE
        val last = last()
        val now = now()
        val offAt = prefs.getLong("screenOffAt", 0)
        val offBoot = if (prefs.contains("screenOffBoot")) prefs.getInt("screenOffBoot", -1) else null
        val off = screenOffFor(offAt, offBoot, now)
        val kind = kindOf(last, now, if (off == null) 0 else now.elapsed - off)
        val edit = prefs.edit()
            .putInt("boot", now.boot)
            .putLong("elapsed", now.elapsed)
            .putLong("slept", now.slept)
            .remove("screenOffAt")
            .remove("screenOffBoot")
        // For the problem report: what this unit does when the car starts.
        if (kind != Kind.NONE || offAt > 0) {
            val time = SimpleDateFormat("MM-dd HH:mm:ss", Locale.US).format(Date())
            val line = "$time $kind: boot ${last?.boot} to ${now.boot}, up ${now.elapsed / 1000} s, " +
                "slept ${sleptSince(last, now) / 1000} s, " +
                "screen off ${when {
                    off != null -> "${off / 1000} s"
                    offAt > 0 -> "before a restart"
                    else -> "not seen"
                }}"
            edit.putString("log", (history(context).lines().filter { it.isNotEmpty() } + line).takeLast(10).joinToString("\n"))
        }
        edit.apply()
        return kind
    }

    companion object {
        private const val MINUTE = 60_000L
        private const val JUST_BOOTED = 3 * MINUTE
        private const val NEW_DRIVE = 10 * MINUTE
        private const val SHORT_STOP = MINUTE / 2

        fun history(context: Context): String =
            context.getSharedPreferences("carStart", Context.MODE_PRIVATE).getString("log", null) ?: ""

        /** A new boot sets both clocks back to nothing. */
        private fun newBoot(last: Moment, now: Moment) =
            now.boot != last.boot || now.elapsed < last.elapsed

        /** Deep sleep since [last]. After a new boot only this boot's sleep is known. */
        fun sleptSince(last: Moment?, now: Moment): Long =
            if (last == null || newBoot(last, now)) now.slept else now.slept - last.slept

        /**
         * How long ago the screen went off, or null when that is not known: the
         * elapsed clock starts again at each boot, so a time from another boot means nothing.
         */
        fun screenOffFor(offAt: Long, offBoot: Int?, now: Moment): Long? =
            if (offAt <= 0 || offBoot != now.boot || offAt > now.elapsed) null else now.elapsed - offAt

        fun kindOf(last: Moment?, now: Moment, screenOffAt: Long): Kind {
            if (last == null) return if (now.elapsed < JUST_BOOTED) Kind.START else Kind.NONE
            if (newBoot(last, now)) return Kind.START
            val slept = sleptSince(last, now)
            return when {
                slept >= NEW_DRIVE -> Kind.START
                screenOffAt > 0 && now.elapsed - screenOffAt >= NEW_DRIVE -> Kind.START
                slept >= SHORT_STOP -> Kind.WAKE
                else -> Kind.NONE
            }
        }
    }
}
