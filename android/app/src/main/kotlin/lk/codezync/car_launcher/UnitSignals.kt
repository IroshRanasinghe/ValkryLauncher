package lk.codezync.car_launcher

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.net.Uri
import android.provider.Settings

/**
 * The head unit's own settings, read to find the one that follows the car's
 * headlights. Units have no common way to tell: some switch to night mode,
 * others change a setting or a system property of their own.
 */
class UnitSignals(private val context: Context) {

    private val tables = mapOf(
        "system" to Settings.System.CONTENT_URI,
        "global" to Settings.Global.CONTENT_URI,
        "secure" to Settings.Secure.CONTENT_URI,
    )

    /** Everything readable now, as "where:name" to value. Not on the main thread. */
    fun all(): Map<String, String> {
        val out = HashMap<String, String>()
        night()?.let { out[NIGHT] = it }
        for ((table, uri) in tables) {
            try {
                context.contentResolver.query(uri, arrayOf("name", "value"), null, null, null)?.use { c ->
                    while (c.moveToNext()) {
                        val name = c.getString(0) ?: continue
                        out["$table:$name"] = (c.getString(1) ?: "").take(200)
                    }
                }
            } catch (_: Exception) {
                // Android may keep a table to itself.
            }
        }
        try {
            val p = ProcessBuilder("getprop").redirectErrorStream(true).start()
            val line = Regex("""^\[(.+?)]: \[(.*)]$""")
            p.inputStream.bufferedReader().useLines { lines ->
                lines.forEach { l ->
                    line.find(l)?.let { out["prop:${it.groupValues[1]}"] = it.groupValues[2].take(200) }
                }
            }
            p.destroy()
        } catch (_: Exception) {}
        return out
    }

    /** One of them, or null when it can't be read. */
    fun one(key: String): String? {
        if (key == NIGHT) return night()
        val table = key.substringBefore(':')
        val name = key.substringAfter(':')
        return try {
            if (table == "prop") prop(name) else setting(tables[table] ?: return null, name)
        } catch (_: Exception) {
            null
        }
    }

    private fun night() = when (
        context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
    ) {
        Configuration.UI_MODE_NIGHT_YES -> "1"
        Configuration.UI_MODE_NIGHT_NO -> "0"
        else -> null
    }

    private fun setting(uri: Uri, name: String): String? =
        context.contentResolver.query(Uri.withAppendedPath(uri, name), arrayOf("value"), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }

    @SuppressLint("PrivateApi") // falls back to the getprop command
    private fun prop(name: String): String? = try {
        Class.forName("android.os.SystemProperties")
            .getMethod("get", String::class.java).invoke(null, name) as? String
    } catch (_: Exception) {
        ProcessBuilder("getprop", name).start().inputStream.bufferedReader().use { it.readText().trim() }
    }?.ifEmpty { null }

    private companion object {
        const val NIGHT = "night:mode"
    }
}
