package lk.codezync.car_launcher

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.speech.tts.TextToSpeech
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.io.ByteArrayOutputStream

/**
 * Notification access is what lets the launcher read media sessions
 * ("now playing"). It also reads turn-by-turn notifications from navigation
 * apps so the home screen can show the next turn.
 */
class MediaListenerService : NotificationListenerService() {

    companion object {
        private val navPackages = setOf(
            "com.google.android.apps.maps",
            "com.waze",
            "com.here.app.maps",
            "com.sygic.aura",
            "app.organicmaps",
            "com.mapswithme.maps.pro",
        )

        private val main = Handler(Looper.getMainLooper())

        /** Latest next-turn info, or null when not navigating. */
        @Volatile
        var lastNav: Map<String, Any?>? = null
            private set

        /** Set by MainActivity while the Flutter side is listening. */
        var onNav: ((Map<String, Any?>?) -> Unit)? = null

        private val messagePackages = setOf(
            "com.whatsapp", "com.whatsapp.w4b",
            "com.google.android.apps.messaging", "com.android.mms",
            "com.samsung.android.messaging", "org.telegram.messenger",
            "com.viber.voip", "com.facebook.orca", "com.imo.android.imoim",
            "jp.naver.line.android", "com.skype.raider",
        )

        /** Set by MainActivity while Flutter listens for messages. */
        var onMessage: ((Map<String, Any?>) -> Unit)? = null

        /** Tap targets of recent messages, by notification key. */
        val messageIntents = LinkedHashMap<String, PendingIntent>()

        /** Set by MainActivity while Flutter listens for calls. */
        var onCall: ((Map<String, Any?>) -> Unit)? = null

        /** Answer / decline / hang-up buttons of call notifications. */
        val callActions = HashMap<String, List<Notification.Action>>()
        val callIntents = HashMap<String, PendingIntent>()

        private fun publish(nav: Map<String, Any?>?) {
            lastNav = nav
            main.post { onNav?.invoke(nav) }
        }
    }

    private var navKey: String? = null
    private var lastMessage = ""
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    override fun onDestroy() {
        tts?.shutdown()
        super.onDestroy()
    }

    private fun prefs() = getSharedPreferences("messages", Context.MODE_PRIVATE)

    private fun speak(text: String) {
        val t = tts
        if (t == null) {
            tts = TextToSpeech(this) { status ->
                ttsReady = status == TextToSpeech.SUCCESS
                if (ttsReady) speak(text)
            }
            return
        }
        if (ttsReady) t.speak(text, TextToSpeech.QUEUE_ADD, null, "msg" + text.hashCode())
    }

    /** Messages from WhatsApp, SMS, Telegram...: pop-up and read aloud. */
    private fun handleMessage(sbn: StatusBarNotification): Boolean {
        val n = sbn.notification
        val isMsg = n.category == Notification.CATEGORY_MESSAGE || sbn.packageName in messagePackages
        if (!isMsg || sbn.isOngoing || sbn.packageName == packageName) return false
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return true
        val x = n.extras
        val sender = (x.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
            ?: x.getCharSequence(Notification.EXTRA_TITLE))?.toString().orEmpty()
        val text = x.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
        if (sender.isEmpty() || text.isEmpty()) return true
        if (Regex("^[0-9]+ new messages?").containsMatchIn(text)) return true
        val sig = sbn.packageName + "|" + sender + "|" + text
        if (sig == lastMessage) return true // apps often re-post the same one
        lastMessage = sig
        n.contentIntent?.let {
            messageIntents[sbn.key] = it
            while (messageIntents.size > 20) messageIntents.remove(messageIntents.keys.first())
        }
        val p = prefs()
        if (p.getBoolean("popup", true)) {
            val msg = mapOf(
                "key" to sbn.key, "package" to sbn.packageName,
                "sender" to sender, "text" to text,
            )
            main.post { onMessage?.invoke(msg) }
        }
        when (p.getInt("read", 0)) {
            1 -> speak("Message from $sender")
            2 -> speak("$sender says: $text")
        }
        return true
    }

    override fun onListenerConnected() {
        // Only look for an active navigation card; old messages stay quiet.
        activeNotifications?.filter { isNavigation(it) }?.forEach { onNotificationPosted(it) }
        activeNotifications?.forEach { handleCall(it) }
    }

    /**
     * Phone calls from any dialer (including the head unit's Bluetooth
     * phone app): shown as a big banner with the call's own buttons.
     */
    private fun handleCall(sbn: StatusBarNotification): Boolean {
        val n = sbn.notification
        if (n.category != Notification.CATEGORY_CALL || sbn.packageName == packageName) return false
        val x = n.extras
        val caller = x.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = x.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
        val actions = n.actions?.toList().orEmpty()
        callActions[sbn.key] = actions
        n.contentIntent?.let { callIntents[sbn.key] = it }
        val call = mapOf(
            "key" to sbn.key,
            "package" to sbn.packageName,
            "caller" to caller,
            "text" to text,
            "actions" to actions.map { it.title?.toString().orEmpty() },
            "chronometer" to x.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER),
            "since" to n.`when`,
        )
        main.post { onCall?.invoke(call) }
        return true
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (handleCall(sbn)) return
        if (handleMessage(sbn)) return
        if (!isNavigation(sbn)) return
        val n = sbn.notification
        val x = n.extras
        val title = x.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (x.getCharSequence(Notification.EXTRA_TEXT)
            ?: x.getCharSequence(Notification.EXTRA_BIG_TEXT))?.toString().orEmpty()
        val sub = x.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString().orEmpty()
        if (title.isEmpty() && text.isEmpty()) return
        navKey = sbn.key
        val arrow = try {
            n.getLargeIcon()?.loadDrawable(this)?.let { toPng(it) }
        } catch (e: Exception) {
            null
        }
        publish(
            mapOf(
                "package" to sbn.packageName,
                "title" to title,   // usually the distance, e.g. "300 m"
                "text" to text,     // usually the instruction / road
                "sub" to sub,       // ETA line when the app provides one
                "arrow" to arrow,
            )
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (callActions.remove(sbn.key) != null) {
            callIntents.remove(sbn.key)
            val key = sbn.key
            main.post { onCall?.invoke(mapOf("key" to key, "removed" to true)) }
        }
        if (sbn.key == navKey) {
            navKey = null
            publish(null)
        }
    }

    private fun isNavigation(sbn: StatusBarNotification): Boolean {
        val n = sbn.notification
        if (n.category == Notification.CATEGORY_NAVIGATION) return true
        return sbn.packageName in navPackages && sbn.isOngoing
    }

    private fun toPng(d: Drawable): ByteArray {
        val size = 128
        val bmp = if (d is BitmapDrawable && d.bitmap != null) {
            Bitmap.createScaledBitmap(d.bitmap, size, size, true)
        } else {
            Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also {
                d.setBounds(0, 0, size, size)
                d.draw(Canvas(it))
            }
        }
        return ByteArrayOutputStream().use {
            bmp.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    }
}
