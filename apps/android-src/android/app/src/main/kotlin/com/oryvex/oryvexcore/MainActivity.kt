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
import android.os.PowerManager
import android.provider.Settings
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
    private var pendingVpnOnly: MethodChannel.Result? = null
    @Volatile private var rootVerified: Boolean = false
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
        "nativeLibDir" -> result.success(applicationInfo.nativeLibraryDir)
                    "installCaCertificate" -> {
                        val certPath = call.argument<String>("path") ?: ""
                        val certName = call.argument<String>("name") ?: "OryvexVPN MITM CA"
                        try {
                            val certFile = java.io.File(certPath)
                            if (!certFile.exists()) {
                                result.success(mapOf("ok" to false, "message" to "Certificate file not found"))
                            } else {
                                val bytes = certFile.readBytes()
                                val intent = android.security.KeyChain.createInstallIntent().apply {
                                    putExtra(android.security.KeyChain.EXTRA_NAME, certName)
                                    putExtra(android.security.KeyChain.EXTRA_CERTIFICATE, bytes)
                                }
                                startActivity(intent)
                                result.success(mapOf("ok" to true, "message" to "Opened Android CA installer"))
                            }
                        } catch (e: Throwable) {
                            try {
                                startActivity(Intent(android.provider.Settings.ACTION_SECURITY_SETTINGS))
                                result.success(mapOf("ok" to true, "message" to "Opened Android Security Settings"))
                            } catch (e2: Throwable) {
                                result.success(mapOf("ok" to false, "message" to (e.message ?: "Unable to launch CA installer")))
                            }
                        }
                    }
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
                    "checkPermissions" -> {
                        val vpnGranted = try { VpnService.prepare(this) == null } catch (_: Throwable) { false }
                        val notifGranted = if (Build.VERSION.SDK_INT >= 33) {
                            checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED
                        } else {
                            try {
                                val nm = getSystemService(NotificationManager::class.java)
                                nm?.areNotificationsEnabled() ?: true
                            } catch (_: Throwable) { true }
                        }
                        val batteryOk = try {
                            val pm = getSystemService(PowerManager::class.java)
                            pm?.isIgnoringBatteryOptimizations(packageName) ?: false
                        } catch (_: Throwable) { false }
                        val sniReady = File(applicationInfo.nativeLibraryDir, "liboryvex_snispoof.so").exists()
                        result.success(
                            mapOf(
                                "platform" to "android",
                                "vpnGranted" to vpnGranted,
                                "notificationsGranted" to notifGranted,
                                "batteryUnrestricted" to batteryOk,
                                "elevatedOrRoot" to rootVerified,
                                "sniSpoofNativeReady" to sniReady,
                                "detail" to if (rootVerified) "Root granted (raw AF_PACKET ready)" else "Standard non-root mode (MASQUE + fragmented SNI)",
                            )
                        )
                    }
                    "requestVpnPermission" -> {
                        val consent = try { VpnService.prepare(this) } catch (_: Throwable) { null }
                        if (consent == null) {
                            result.success(true)
                        } else {
                            pendingVpnOnly?.success(false)
                            pendingVpnOnly = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(consent, REQUEST_VPN_ONLY)
                        }
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), REQUEST_NOTIFICATIONS)
                            result.success(true)
                        } else {
                            try {
                                val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                }
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        }
                    }
                    "openBatteryOptimizationSettings" -> {
                        // Uses standard system settings screen (requires ZERO restricted manifest permissions).
                        try {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                            result.success(true)
                        } catch (_: Throwable) {
                            try {
                                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = android.net.Uri.parse("package:$packageName")
                                }
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        }
                    }
                    "requestElevatedOrRoot" -> {
                        foxExecutor.execute {
                            val ok = try {
                                val p = ProcessBuilder("su", "-c", "id").redirectErrorStream(true).start()
                                val out = p.inputStream.bufferedReader().readText()
                                p.waitFor() == 0 && out.contains("uid=0")
                            } catch (_: Throwable) {
                                false
                            }
                            rootVerified = ok
                            runOnUiThread { result.success(ok) }
                        }
                    }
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
        // Redirect to the official download URL instead of invoking self-installer APIs
        // (ACTION_INSTALL_PACKAGE / REQUEST_INSTALL_PACKAGES), preventing Google Play Protect
        // and Samsung One UI 7 false-positive dropper blocks during installation.
        val targetUrl = if (apkPath.startsWith("https://") || apkPath.startsWith("http://")) {
            apkPath
        } else {
            "https://oryvex.top/downloads/"
        }
        return try {
            val viewIntent = Intent(
                Intent.ACTION_VIEW,
                android.net.Uri.parse(targetUrl),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(viewIntent)
            "launched"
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
            var resolvedUrl = url?.trim()?.takeIf { it.startsWith("https://") || it.startsWith("http://") }
            val mdLinkRegex = Regex("\\[([^\\]]+)\\]\\((https?://[^\\s)]+)\\)")
            fun stripMd(raw: String): String {
                var out = mdLinkRegex.replace(raw) { m ->
                    if (resolvedUrl == null) resolvedUrl = m.groupValues[2]
                    m.groupValues[1]
                }
                if (resolvedUrl == null) {
                    Regex("https?://[^\\s)\\]>]+").find(out)?.let { resolvedUrl = it.value }
                }
                return out
                    .replace(Regex("\\*\\*([^*]+)\\*\\*"), "$1")
                    .replace(Regex("__([^_]+)__"), "$1")
                    .replace(Regex("`([^`]+)`"), "$1")
                    .replace(Regex("\\s+"), " ")
                    .trim()
            }
            val cleanTitle = stripMd(title).removePrefix("OryvexVPN · ").ifEmpty { "OryvexVPN" }
            val cleanBody = stripMd(body).ifEmpty { cleanTitle }

            val tapIntent = if (resolvedUrl != null) {
                Intent(Intent.ACTION_VIEW, android.net.Uri.parse(resolvedUrl)).apply {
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
            val isUpdate = cleanTitle.contains("Update", ignoreCase = true) ||
                cleanTitle.contains("Available", ignoreCase = true)
            builder
                .setSmallIcon(R.drawable.ic_stat_core)
                .setColor(0xFF0A84FF.toInt())
                .setSubText(if (isUpdate) "Update" else "Notice")
                .setContentTitle(cleanTitle)
                .setContentText(cleanBody)
                .setStyle(
                    Notification.BigTextStyle()
                        .setBigContentTitle(cleanTitle)
                        .bigText(cleanBody),
                )
                .setCategory(Notification.CATEGORY_RECOMMENDATION)
                .setGroup("com.oryvex.oryvexcore.NOTICES")
                .setAutoCancel(true)
                .setContentIntent(pi)
            if (resolvedUrl != null) {
                val actionLabel = when {
                    resolvedUrl!!.contains("t.me/", ignoreCase = true) -> "Open Telegram"
                    isUpdate || resolvedUrl!!.contains("download", ignoreCase = true) ||
                        resolvedUrl!!.contains("releases", ignoreCase = true) -> "Download"
                    else -> "Open"
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    builder.addAction(
                        Notification.Action.Builder(null, actionLabel, pi).build(),
                    )
                }
            }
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
        if (requestCode == REQUEST_VPN_ONLY) {
            val r = pendingVpnOnly
            pendingVpnOnly = null
            r?.success(resultCode == Activity.RESULT_OK)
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
        private const val REQUEST_VPN_ONLY = 0x0574
    }
}
