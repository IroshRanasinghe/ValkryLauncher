package lk.codezync.car_launcher

import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.view.View
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Hosts normal Android home-screen widgets (clock, music, calendar...)
 * so they can be shown inside the Flutter home screen.
 */
class WidgetHost(private val activity: Activity) {

    val host = AppWidgetHost(activity.applicationContext, 1024)
    private val manager = AppWidgetManager.getInstance(activity)

    fun start() = try { host.startListening() } catch (_: Exception) {}
    fun stop() = try { host.stopListening() } catch (_: Exception) {}

    /** Shows Android's widget picker, then the widget's own setup screen. */
    fun pick(extra: ExtraChannel, done: (Int?) -> Unit) {
        val id = host.allocateAppWidgetId()
        val pick = Intent(AppWidgetManager.ACTION_APPWIDGET_PICK)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        extra.startForResult(pick) { code, _ ->
            if (code != Activity.RESULT_OK) {
                host.deleteAppWidgetId(id); return@startForResult done(null)
            }
            val info = manager.getAppWidgetInfo(id)
            if (info?.configure == null) return@startForResult done(id)
            val cfg = Intent(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE)
                .setComponent(info.configure)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            extra.startForResult(cfg) { c2, _ ->
                if (c2 == Activity.RESULT_OK) done(id) else {
                    host.deleteAppWidgetId(id); done(null)
                }
            }
        }
    }

    fun remove(id: Int) = host.deleteAppWidgetId(id)

    fun label(id: Int): String? = manager.getAppWidgetInfo(id)?.loadLabel(activity.packageManager)

    /** Platform view "car_launcher/widget", created with {"id": widgetId}. */
    inner class Factory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
            val id = ((args as? Map<*, *>)?.get("id") as? Number)?.toInt() ?: -1
            val info = manager.getAppWidgetInfo(id)
            val view: View = if (info != null) {
                host.createView(activity, id, info).apply { setAppWidget(id, info) }
            } else {
                android.widget.TextView(activity).apply { text = "Widget removed" }
            }
            return object : PlatformView {
                override fun getView() = view
                override fun dispose() {}
            }
        }
    }
}
