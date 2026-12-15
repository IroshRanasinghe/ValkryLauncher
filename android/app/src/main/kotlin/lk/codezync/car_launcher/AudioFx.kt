package lk.codezync.car_launcher

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.media.audiofx.AudioEffect
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer

/**
 * Equaliser, bass boost and loudness for every music app that announces its
 * audio session (most players do), plus the global output mix (session 0),
 * which many head units honour.
 */
object AudioFx {
    private class Fx(val eq: Equalizer?, val bass: BassBoost?, val loud: LoudnessEnhancer?)

    private val sessions = HashMap<Int, Fx>()
    private var prefs: SharedPreferences? = null

    fun init(ctx: Context) {
        if (prefs != null) return
        prefs = ctx.applicationContext.getSharedPreferences("audiofx", Context.MODE_PRIVATE)
        open(0)
    }

    val enabled get() = prefs?.getBoolean("enabled", false) ?: false

    @Synchronized
    fun open(session: Int) {
        if (sessions.containsKey(session)) return
        val fx = Fx(
            eq = try { Equalizer(0, session) } catch (e: Throwable) { null },
            bass = try { BassBoost(0, session) } catch (e: Throwable) { null },
            loud = try { LoudnessEnhancer(session) } catch (e: Throwable) { null },
        )
        if (fx.eq == null && fx.bass == null && fx.loud == null) return
        sessions[session] = fx
        apply(fx)
    }

    @Synchronized
    fun close(session: Int) {
        if (session == 0) return
        sessions.remove(session)?.let {
            it.eq?.release(); it.bass?.release(); it.loud?.release()
        }
    }

    /** Band layout and presets, read from any working equaliser. */
    @Synchronized
    fun info(): Map<String, Any?> {
        val eq = sessions.values.firstNotNullOfOrNull { it.eq }
            ?: return mapOf("available" to false)
        val bands = eq.numberOfBands.toInt()
        val range = eq.bandLevelRange
        val p = prefs!!
        return mapOf(
            "available" to true,
            "enabled" to enabled,
            "min" to range[0].toInt(),
            "max" to range[1].toInt(),
            "freqs" to (0 until bands).map { eq.getCenterFreq(it.toShort()) / 1000 }, // Hz
            "levels" to (0 until bands).map { p.getInt("band$it", 0) },
            "presets" to (0 until eq.numberOfPresets).map { eq.getPresetName(it.toShort()) },
            "bass" to p.getInt("bass", 0),
            "loud" to p.getInt("loud", 0),
            "bassAvailable" to sessions.values.any { it.bass?.strengthSupported == true },
        )
    }

    /** Levels of a built-in preset (millibels per band). */
    @Synchronized
    fun presetLevels(index: Int): List<Int> {
        val eq = sessions.values.firstNotNullOfOrNull { it.eq } ?: return emptyList()
        return try {
            eq.usePreset(index.toShort())
            (0 until eq.numberOfBands).map { eq.getBandLevel(it.toShort()).toInt() }
        } catch (e: Throwable) {
            emptyList()
        }
    }

    @Synchronized
    fun set(enabled: Boolean, levels: List<Int>, bass: Int, loud: Int) {
        val e = prefs!!.edit()
        e.putBoolean("enabled", enabled)
        levels.forEachIndexed { i, v -> e.putInt("band$i", v) }
        e.putInt("bass", bass).putInt("loud", loud).apply()
        sessions.values.forEach { apply(it) }
    }

    private fun apply(fx: Fx) {
        val p = prefs ?: return
        val on = p.getBoolean("enabled", false)
        try {
            fx.eq?.let { eq ->
                for (i in 0 until eq.numberOfBands) {
                    eq.setBandLevel(i.toShort(), p.getInt("band$i", 0).toShort())
                }
                eq.enabled = on
            }
        } catch (_: Throwable) {}
        try {
            fx.bass?.let {
                if (it.strengthSupported) it.setStrength(p.getInt("bass", 0).toShort())
                it.enabled = on && p.getInt("bass", 0) > 0
            }
        } catch (_: Throwable) {}
        try {
            fx.loud?.let {
                it.setTargetGain(p.getInt("loud", 0))
                it.enabled = on && p.getInt("loud", 0) > 0
            }
        } catch (_: Throwable) {}
    }
}

/** Players broadcast when they open / close an audio session. */
class AudioSessionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AudioFx.init(context)
        val session = intent.getIntExtra(AudioEffect.EXTRA_AUDIO_SESSION, -1)
        if (session < 0) return
        when (intent.action) {
            AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION -> AudioFx.open(session)
            AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION -> AudioFx.close(session)
        }
    }
}
