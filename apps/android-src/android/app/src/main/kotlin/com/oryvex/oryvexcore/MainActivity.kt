package com.oryvex.oryvexcore

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.VpnService
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * The Flutter <-> service bridge.
 *
 *  oryvexcore/core   (methods)  configDir, requestNotifications, requestAddQuickTile, status,
 *                               since, start, stop, openUrl (release page / download),
 *                               deviceInfo (ABIs, for updates)
 *  oryvexcore/events (stream)   {type: line|vpn|exit, run: <session id>, seq: <line no>, ...}
 */
class MainActivity : FlutterActivity() {

    private class Pending(val request: StartRequest, val result: MethodChannel.Result)

    private var pending: Pending? = null
    private var pendingFilePick: MethodChannel.Result? = null
    private var sink: EventChannel.EventSink? = null
    private val foxExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "oryvex-fox-bridge").apply { isDaemon = true }
    }
    private val listener: (Map<String, Any?>) -> Unit = { event ->
        // Lines arrive on the core's reader thread; the sink may only be used on the main thread.
        runOnUiThread {
            try { sink?.success(event) } catch (_: Throwable) {}
        }
    }


    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        OryvexUpdateNoticeJobService.schedule(this)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "oryvexcore/core").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "configDir" -> result.success(filesDir.absolutePath)
                    "pickConfigFile" -> {
                        pendingFilePick?.success(null)
                        pendingFilePick = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*" + "/" + "*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQUEST_PICK_FILE)
                    }
                    "requestNotifications" -> {
                        requestNotificationPermission()
                        result.success(null)
                    }
                    "showNotification" -> {
                        val id = call.argument<Number>("id")?.toInt() ?: 2001
                        val title = call.argument<String>("title") ?: "OryvexVPN"
                        val body = call.argument<String>("body") ?: ""
                        val url = call.argument<String>("url")
                        showAppNotification(id, title, body, url)
                        result.success(true)
                    }
                    "requestAddQuickTile" -> requestAddQuickTile(result)
                    "status" -> result.success(CoreBus.snapshot())
                    "since" -> {
                        val after = call.argument<Number>("seq")?.toLong() ?: 0L
                        result.success(CoreBus.since(after))
                    }
                    "start" -> {
                        val req = StartRequest(
                            args = call.argument<List<String>>("args") ?: emptyList(),
                            vpn = call.argument<Boolean>("vpn") ?: true,
                            socksPort = call.argument<Number>("socksPort")?.toInt() ?: 1819,
                            fakeDns = call.argument<Boolean>("fakeDns") ?: true,
                            ipv6 = call.argument<Boolean>("ipv6") ?: true,
                            runId = call.argument<Number>("runId")?.toLong() ?: System.currentTimeMillis(),
                            protocol = call.argument<String>("protocol") ?: "auto",
                            veyloBypassApps = call.argument<List<String>>("veyloBypassApps") ?: emptyList(),
                            veyloBlockedApps = call.argument<List<String>>("veyloBlockedApps") ?: emptyList(),
                        )
                        if (req.vpn || req.protocol == "dns") {
                            val consent = try { VpnService.prepare(this) } catch (_: Throwable) { null }
                            if (consent != null) {
                                pending?.result?.error("VPN_DENIED", "superseded by a newer request", null)
                                pending = Pending(req, result)
                                startActivityForResult(consent, REQUEST_VPN)
                                return@setMethodCallHandler
                            }
                        }
                        launch(req, result)
                    }
                    "stop" -> {
                        OryvexVpnService.stop(this)
                        result.success(true)
                    }
                    "listInstalledApps" -> {
                        val pm = packageManager
                        val apps = pm.getInstalledApplications(0)
                            .filter { it.packageName != packageName }
                            .map { info ->
                                val isSys = (info.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0
                                mapOf(
                                    "packageName" to info.packageName,
                                    "label" to (pm.getApplicationLabel(info)?.toString() ?: info.packageName),
                                    "isSystem" to isSys,
                                )
                            }
                            .sortedWith(compareBy<Map<String, Any>>({ it["isSystem"] as Boolean }, { (it["label"] as String).lowercase() }))
                        result.success(apps)
                    }
                    "openCloudflareTemplate" -> {
                        val uri = android.net.Uri.parse(call.argument<String>("url") ?: "")
                        val permitted = uri.scheme == "https" && uri.host == "dash.cloudflare.com" &&
                            uri.path == "/profile/api-tokens" && (uri.port == -1 || uri.port == 443)
                        val opened = if (!permitted) false else try {
                            CustomTabsIntent.Builder().build().launchUrl(this, uri)
                            true
                        } catch (_: Throwable) { false }
                        result.success(opened)
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        if (!url.startsWith("https://") && !url.startsWith("http://")) {
                            result.success(false)
                        } else {
                            val opened = try {
                                startActivity(
                                    Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                )
                                true
                            } catch (_: Throwable) {
                                false
                            }
                            result.success(opened)
                        }
                    }
                    "foxRequest" -> {
                        val method = call.argument<String>("method") ?: "GET"
                        val path = call.argument<String>("path") ?: ""
                        val body = call.argument<String>("body")
                        foxExecutor.execute {
                            try {
                                val response = FoxBridge.request(this, method, path, body)
                                runOnUiThread { result.success(response) }
                            } catch (e: Throwable) {
                                runOnUiThread { result.error("FOX_SERVICE", e.message ?: "Fox service unavailable", null) }
                            }
                        }
                    }
                    "updateDir" -> {
                        val dir = File(cacheDir, "updates").apply { mkdirs() }
                        result.success(dir.absolutePath)
                    }
                    "installApk" -> {
                        val apkPath = call.argument<String>("path") ?: ""
                        result.success(installDownloadedApk(apkPath))
                    }
                    "deviceInfo" -> result.success(
                        mapOf(
                            "abis" to Build.SUPPORTED_ABIS.toList(),
                            "sdk" to Build.VERSION.SDK_INT,
                        )
                    )
                    else -> result.notImplemented()
                }
            } catch (e: Throwable) {
                result.error("NATIVE_ERROR", e.message ?: e.javaClass.simpleName, null)
            }
        }

        EventChannel(messenger, "oryvexcore/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sink = events
                CoreBus.removeListener(listener)
                CoreBus.addListener(listener)
            }

            override fun onCancel(arguments: Any?) {
                CoreBus.removeListener(listener)
                sink = null
            }
        })
    }


    private fun installDownloadedApk(apkPath: String): String {
        if (apkPath.isBlank()) return "error:Empty APK path"
        val file = File(apkPath)
        if (!file.exists() || !file.isFile || file.length() < 1024L) {
            return "error:Downloaded APK file is missing or incomplete"
        }
        try {
            file.inputStream().use { ins ->
                val b0 = ins.read()
                val b1 = ins.read()
                if (b0 != 0x50 || b1 != 0x4B) {
                    return "error:Downloaded file is not a valid APK package"
                }
            }
        } catch (e: Throwable) {
            return "error:Could not read APK (${e.message ?: e.javaClass.simpleName})"
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                try {
                    val permIntent = Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        android.net.Uri.parse("package:$packageName"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(permIntent)
                } catch (_: Throwable) {
                    val fallbackPerm = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.parse("package:$packageName"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(fallbackPerm)
                }
                return "permission_required"
            }
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            // Explicitly grant URI read permission to every resolved installer package (MIUI/HyperOS/ColorOS/OneUI).
            try {
                val resInfo = packageManager.queryIntentActivities(viewIntent, PackageManager.MATCH_DEFAULT_ONLY)
                for (info in resInfo) {
                    grantUriPermission(
                        info.activityInfo.packageName,
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                }
            } catch (_: Throwable) {}
            try {
                startActivity(viewIntent)
                return "launched"
            } catch (_: Throwable) {
                @Suppress("DEPRECATION")
                val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                    data = uri
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                    putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                    putExtra(Intent.EXTRA_RETURN_RESULT, false)
                }
                startActivity(installIntent)
                return "launched"
            }
        } catch (e: Throwable) {
            "error:${e.message ?: e.javaClass.simpleName}"
        }
    }

    private fun showAppNotification(id: Int, title: String, body: String, url: String?) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted = checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
                if (!granted) return
            }
            val nm = getSystemService(NotificationManager::class.java) ?: return
            val channelId = "oryvex_alerts"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(
                    channelId,
                    "OryvexVPN Updates & Notices",
                    NotificationManager.IMPORTANCE_HIGH,
                )
                ch.description = "Release updates and important service announcements"
                nm.createNotificationChannel(ch)
            }
            val tapIntent = if (url != null && (url.startsWith("https://") || url.startsWith("http://"))) {
                Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            } else {
                Intent(this, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            val pi = PendingIntent.getActivity(this, id, tapIntent, flags)
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, channelId)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
            builder
                .setSmallIcon(R.drawable.ic_stat_core)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(pi)
            nm.notify(id, builder.build())
        } catch (_: Throwable) {}
    }

    private fun requestAddQuickTile(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("unsupported")
            return
        }
        val statusBarManager = getSystemService(StatusBarManager::class.java)
        if (statusBarManager == null) {
            result.success("error")
            return
        }
        statusBarManager.requestAddTileService(
            ComponentName(this, OryvexTileService::class.java),
            getString(R.string.app_name),
            Icon.createWithResource(this, R.drawable.ic_stat_core),
            mainExecutor,
        ) { resultCode ->
            val status = when (resultCode) {
                StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "added"
                StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "already_added"
                StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "not_added"
                else -> "error"
            }
            result.success(status)
        }
    }

    private fun launch(req: StartRequest, result: MethodChannel.Result) {
        try {
            OryvexVpnService.start(this, req)
            result.success(true)
        } catch (e: Throwable) {
            result.error("START_FAILED", e.message ?: "could not start the service", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_PICK_FILE) {
            val cb = pendingFilePick
            pendingFilePick = null
            if (cb != null) {
                val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
                if (uri == null) {
                    cb.success(null)
                } else {
                    try {
                        val text = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
                        cb.success(mapOf("path" to uri.toString(), "content" to text))
                    } catch (e: Throwable) {
                        cb.error("file_read_failed", e.message ?: "Could not read selected file", null)
                    }
                }
            }
            return
        }
        if (requestCode != REQUEST_VPN) return
        val p = pending ?: return
        pending = null
        if (resultCode == Activity.RESULT_OK) {
            launch(p.request, p.result)
        } else {
            p.result.error("VPN_DENIED", "VPN permission denied", null)
        }
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), REQUEST_NOTIFICATIONS)
        }
    }

    override fun onDestroy() {
        CoreBus.removeListener(listener)
        sink = null
        foxExecutor.shutdownNow()
        super.onDestroy()
    }

    companion object {
        private const val REQUEST_VPN = 0x0571
        private const val REQUEST_NOTIFICATIONS = 0x0572
        private const val REQUEST_PICK_FILE = 0x0573
    }
}
