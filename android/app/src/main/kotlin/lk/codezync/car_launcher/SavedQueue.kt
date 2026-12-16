package lk.codezync.car_launcher

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors

/**
 * What the launcher's player was playing, kept for the next car start. Head
 * units lose power without warning, so it is saved while playing.
 */
class SavedQueue(context: Context) {
    class Saved(val items: List<MusicService.Item>, val index: Int, val position: Int)

    private val file = AtomicFile(fileIn(context))
    private val prefs = context.getSharedPreferences("player", Context.MODE_PRIVATE)

    companion object {
        private val io = Executors.newSingleThreadExecutor()
        private fun fileIn(context: Context) = File(context.filesDir, "player_queue.json")
        fun exists(context: Context) = AtomicFile(fileIn(context)).baseFile.exists()
    }

    fun saveItems(items: List<MusicService.Item>) = io.execute {
        val json = JSONArray()
        for (i in items) {
            json.put(
                JSONObject().put("title", i.title).put("artist", i.artist)
                    .put("uri", i.uri).put("stream", i.stream).put("key", i.key)
            )
        }
        val out = try { file.startWrite() } catch (_: Exception) { return@execute }
        try {
            out.write(json.toString().toByteArray())
            file.finishWrite(out)
        } catch (_: Exception) {
            file.failWrite(out)
        }
    }

    /** The song is saved too, in case the power goes before [saveItems] is done. */
    fun savePlace(uri: String, index: Int, position: Int) =
        prefs.edit().putString("uri", uri).putInt("index", index).putInt("position", position).apply()

    /** Reads off the main thread; null when nothing usable was saved. */
    fun read(done: (Saved?) -> Unit) = io.execute { done(readNow()) }

    private fun readNow(): Saved? = try {
        val json = JSONArray(String(file.readFully()))
        val items = List(json.length()) {
            val o = json.getJSONObject(it)
            MusicService.Item(
                o.getString("title"), o.getString("artist"), o.getString("uri"), o.getBoolean("stream"),
                if (o.has("key")) o.getString("key") else null,
            )
        }
        val uri = prefs.getString("uri", null)
        val at = prefs.getInt("index", 0)
        val index = if (items.getOrNull(at)?.uri == uri) at else items.indexOfFirst { it.uri == uri }
        when {
            items.isEmpty() -> null
            index < 0 -> Saved(items, 0, 0)
            else -> Saved(items, index, prefs.getInt("position", 0))
        }
    } catch (_: Exception) {
        null
    }
}
