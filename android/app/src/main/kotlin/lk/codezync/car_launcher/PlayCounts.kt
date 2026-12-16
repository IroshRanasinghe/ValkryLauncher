package lk.codezync.car_launcher

import android.content.Context

/** How often each song was played in the launcher's own player. */
object PlayCounts {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("play_counts", Context.MODE_PRIVATE)

    fun add(ctx: Context, key: String) {
        val p = prefs(ctx)
        p.edit().putInt(key, p.getInt(key, 0) + 1).apply()
    }

    fun all(ctx: Context): Map<String, Any?> = prefs(ctx).all

    fun clear(ctx: Context) = prefs(ctx).edit().clear().apply()
}
