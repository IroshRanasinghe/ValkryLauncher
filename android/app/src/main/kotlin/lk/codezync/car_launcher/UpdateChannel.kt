package lk.codezync.car_launcher

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Method channel "car_launcher/update": installs a new version of the
 * launcher from an APK file (downloaded, or picked from a USB drive).
 * Android always shows its own "Do you want to update this app?" screen.
 */
class UpdateChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val extra: ExtraChannel,
) {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "car_launcher/update")
    private val statusAction = "${activity.packageName}.INSTALL_STATUS"

    private val statusReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
            if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                @Suppress("DEPRECATION")
                val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                if (confirm != null) {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    activity.startActivity(confirm)
                }
                return
            }
            channel.invokeMethod(
                "installStatus",
                mapOf(
                    "ok" to (status == PackageInstaller.STATUS_SUCCESS),
                    "status" to status,
                    "message" to intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE),
                ),
            )
        }
    }

    init {
        val filter = IntentFilter(statusAction)
        if (Build.VERSION.SDK_INT >= 33) {
            activity.registerReceiver(statusReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            activity.registerReceiver(statusReceiver, filter)
        }
        channel.setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("failed", e.message, null)
            }
        }
    }

    private fun canInstall() =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            activity.packageManager.canRequestPackageInstalls()

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "info" -> {
                val pm = activity.packageManager
                val info = pm.getPackageInfo(activity.packageName, 0)
                @Suppress("DEPRECATION")
                val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                result.success(
                    mapOf(
                        "versionName" to (info.versionName ?: ""),
                        "versionCode" to code,
                        "abis" to Build.SUPPORTED_ABIS.toList(),
                        "canInstall" to canInstall(),
                        "folder" to activity.cacheDir.absolutePath,
                    ),
                )
            }

            // Android's "Install unknown apps" switch for the launcher.
            "allowInstalls" -> {
                if (canInstall() || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    result.success(true); return
                }
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${activity.packageName}"),
                )
                extra.startForResult(intent) { _, _ -> result.success(canInstall()) }
            }

            // Pick an APK (USB drive, Downloads...) and copy it in.
            "pickApk" -> {
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("application/vnd.android.package-archive", "application/octet-stream"),
                    )
                }
                extra.startForResult(intent) { code, data ->
                    val uri = data?.data
                    if (code != Activity.RESULT_OK || uri == null) {
                        result.success(null); return@startForResult
                    }
                    io.execute {
                        try {
                            val out = File(activity.cacheDir, "update.apk")
                            activity.contentResolver.openInputStream(uri)!!.use { input ->
                                out.outputStream().use { input.copyTo(it) }
                            }
                            main.post { result.success(out.absolutePath) }
                        } catch (e: Exception) {
                            main.post { result.error("copy", e.message, null) }
                        }
                    }
                }
            }

            // Name and version inside an APK file, or null if it isn't one.
            "apkInfo" -> {
                val path = call.argument<String>("path")!!
                val info = activity.packageManager.getPackageArchiveInfo(path, 0)
                if (info == null) {
                    result.success(null); return
                }
                @Suppress("DEPRECATION")
                val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                result.success(
                    mapOf(
                        "packageName" to info.packageName,
                        "versionName" to (info.versionName ?: ""),
                        "versionCode" to code,
                    ),
                )
            }

            "install" -> {
                val path = call.argument<String>("path")!!
                io.execute {
                    try {
                        install(File(path))
                        main.post { result.success(true) }
                    } catch (e: Exception) {
                        main.post { result.error("install", e.message, null) }
                    }
                }
            }

            "deleteFile" -> {
                File(call.argument<String>("path")!!).delete()
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    private fun install(apk: File) {
        val installer = activity.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(activity.packageName)
        if (Build.VERSION.SDK_INT >= 31) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("car_launcher.apk", 0, apk.length()).use { out ->
                apk.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            val status = PendingIntent.getBroadcast(
                activity,
                id,
                Intent(statusAction).setPackage(activity.packageName),
                flags,
            )
            session.commit(status.intentSender)
        }
    }
}
