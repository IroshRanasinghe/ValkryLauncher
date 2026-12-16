package lk.codezync.car_launcher

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Crashes and errors, kept on the unit only, so the driver can send them
 * along with a problem report.
 */
object ProblemLog {
    private const val MAX = 30
    private var installed = false

    private fun file(ctx: Context) = File(ctx.filesDir, "problems.json")

    @Synchronized
    fun install(context: Context) {
        if (installed) return
        installed = true
        val ctx = context.applicationContext
        val before = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            try { add(ctx, "Crash", e.stackTraceToString()) } catch (_: Throwable) {}
            before?.uncaughtException(t, e)
        }
        Thread { try { addExits(ctx) } catch (_: Throwable) {} }.start()
    }

    /** Freezes and native crashes since last time (Android 11+ remembers them). */
    private fun addExits(ctx: Context) {
        if (Build.VERSION.SDK_INT < 30) return
        val prefs = ctx.getSharedPreferences("problems", Context.MODE_PRIVATE)
        val seen = prefs.getLong("exitsSeen", 0)
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val exits = am.getHistoricalProcessExitReasons(null, 0, 10).filter { it.timestamp > seen }
        for (x in exits.sortedBy { it.timestamp }) {
            val kind = when (x.reason) {
                ApplicationExitInfo.REASON_ANR -> "Froze"
                ApplicationExitInfo.REASON_CRASH_NATIVE -> "Native crash"
                else -> continue // Java crashes are already in the log
            }
            add(ctx, kind, x.description ?: "", x.timestamp)
        }
        exits.maxOfOrNull { it.timestamp }?.let { prefs.edit().putLong("exitsSeen", it).apply() }
    }

    @Synchronized
    fun add(ctx: Context, kind: String, text: String, time: Long = System.currentTimeMillis()) {
        val list = load(ctx)
        val short = text.take(4000)
        // The same error again and again only counts up.
        val last = list.lastOrNull()
        if (last != null && last.optString("text") == short && last.optString("kind") == kind) {
            last.put("count", last.optInt("count", 1) + 1).put("time", time)
        } else {
            list.add(JSONObject().put("time", time).put("kind", kind).put("text", short).put("count", 1))
        }
        val tmp = File(ctx.filesDir, "problems.tmp")
        tmp.writeText(JSONArray(list.takeLast(MAX)).toString())
        tmp.renameTo(file(ctx))
    }

    private fun load(ctx: Context): MutableList<JSONObject> = try {
        val a = JSONArray(file(ctx).readText())
        MutableList(a.length()) { a.getJSONObject(it) }
    } catch (_: Exception) {
        mutableListOf()
    }

    /** Newest first. */
    @Synchronized
    fun read(ctx: Context): List<Map<String, Any?>> = load(ctx).reversed().map {
        mapOf(
            "time" to it.optLong("time"), "kind" to it.optString("kind"),
            "text" to it.optString("text"), "count" to it.optInt("count", 1),
        )
    }

    @Synchronized
    fun clear(ctx: Context) {
        file(ctx).delete()
    }
}
