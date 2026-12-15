package com.oryvex.oryvexcore

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Background periodic checker for OryvexVPN app updates and live announcements/notices.
 * Uses a SINGLE unified request to https://oryvex.top/api/app-sync (replacing 5 separate
 * release + notice requests to stay well within the Cloudflare Workers free tier) and falls
 * back automatically to the public TernuxPJ/OryvexVirtualVP mirror if primary is unavailable.
 */
class OryvexUpdateNoticeJobService : JobService() {

    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "oryvex-bg-notifier").apply { isDaemon = true }
    }

    override fun onStartJob(params: JobParameters?): Boolean {
        executor.execute {
            try {
                if (!syncFromUnifiedEndpoint()) {
                    checkForUpdatesMirror()
                    checkForNoticesMirror()
                }
            } catch (_: Throwable) {
                // Silent background check; next periodic window will retry.
            } finally {
                jobFinished(params, false)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true

    /**
     * Fetches updates + notices in a single HTTP request to /api/app-sync.
     * Returns true if primary responded with valid JSON, false to trigger mirror fallback.
     */
    private fun syncFromUnifiedEndpoint(): Boolean {
        val raw = httpGet("https://oryvex.top/api/app-sync") ?: return false
        if (!raw.trimStart().startsWith("{")) return false
        val root = JSONObject(raw)

        val rel = root.optJSONObject("release")
        if (rel != null) {
            handleReleaseJson(rel, fromMirror = false)
        }

        val notices = root.optJSONArray("notices")
        if (notices != null) {
            handleNoticesArray(notices)
        }
        return rel != null || notices != null
    }

    private fun handleReleaseJson(json: JSONObject, fromMirror: Boolean) {
        val tag = json.optString("tag_name", json.optString("tag", "")).trim()
        val fallbackUrl = if (fromMirror) {
            "https://github.com/TernuxPJ/OryvexVirtualVP/releases/latest"
        } else {
            "https://oryvex.top/downloads"
        }
        val htmlUrl = json.optString("html_url", fallbackUrl).trim().ifEmpty { fallbackUrl }
        if (tag.isEmpty()) return

        val latest = tag.removePrefix("v").removePrefix("V")
        val current = currentVersionName()
        if (!isNewer(latest, current)) return

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getString(KEY_LAST_VERSION, "") == latest) return
        prefs.edit().putString(KEY_LAST_VERSION, latest).apply()

        postNotification(
            id = NOTIF_ID_UPDATE,
            title = "OryvexVPN Update Available ($tag)",
            text = "A new version of OryvexVPN is ready. Tap to open and update.",
            url = htmlUrl,
        )
    }

    private fun handleNoticesArray(notices: JSONArray) {
        val types = listOf("error", "warn", "info", "success")
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val seenTypes = mutableSetOf<String>()

        for (i in 0 until notices.length()) {
            val obj = notices.optJSONObject(i) ?: continue
            val type = obj.optString("type", "info").trim().lowercase()
            if (seenTypes.contains(type)) continue
            val title = obj.optString("title", "").trim()
            val desc = obj.optString("body", obj.optString("description", "")).trim()
            if (title.isEmpty() && desc.isEmpty()) continue
            seenTypes.add(type)

            val digest = sha256("$type|$title|$desc")
            val key = "last_notice_$type"
            if (prefs.getString(key, "") == digest) continue
            prefs.edit().putString(key, digest).apply()

            val typeIdx = types.indexOf(type).let { if (it >= 0) it else 2 }
            postNotification(
                id = NOTIF_ID_NOTICE_BASE + typeIdx,
                title = title.ifEmpty { "OryvexVPN Notice" },
                text = desc.ifEmpty { title },
                url = null,
            )
        }
    }

    private fun checkForUpdatesMirror() {
        val mirrorEndpoints = listOf(
            "https://oryvex.top/mirror/latest-release.json",
            "https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/latest-release.json",
            "https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/latest-release.json",
            "https://api.github.com/repos/TernuxPJ/OryvexVirtualVP/releases/latest",
        )
        for (url in mirrorEndpoints) {
            val res = httpGet(url)
            if (res != null && res.trimStart().startsWith("{")) {
                handleReleaseJson(JSONObject(res), fromMirror = true)
                return
            }
        }
    }

    private fun checkForNoticesMirror() {
        val types = listOf("error", "warn", "info", "success")
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        for (type in types) {
            val urls = listOf(
                "https://oryvex.top/notice/$type.txt",
                "https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/notice/$type.txt",
                "https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/notice/$type.txt",
            )
            var raw: String? = null
            for (url in urls) {
                val res = httpGet(url)
                if (res != null) {
                    raw = res
                    break
                }
            }
            if (raw == null) continue
            val firstEntry = parseFirstNotice(raw) ?: continue
            val (title, desc) = firstEntry
            val digest = sha256("$type|$title|$desc")
            val key = "last_notice_$type"
            if (prefs.getString(key, "") == digest) continue
            prefs.edit().putString(key, digest).apply()

            postNotification(
                id = NOTIF_ID_NOTICE_BASE + types.indexOf(type),
                title = title.ifEmpty { "OryvexVPN Notice" },
                text = desc.ifEmpty { title },
                url = null,
            )
        }
    }

    private fun parseFirstNotice(raw: String): Pair<String, String>? {
        val lines = raw.lineSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() && !it.startsWith("#") }
            .toList()
        if (lines.isEmpty()) return null
        val first = lines.first().replace(Regex("^\\d+\\.\\s*"), "")
        val sep = first.indexOf(':')
        return if (sep > 0) {
            first.substring(0, sep).trim() to first.substring(sep + 1).trim()
        } else {
            "OryvexVPN Notice" to first
        }
    }

    private fun postNotification(id: Int, title: String, text: String, url: String?) {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val nm = getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Updates & Notices",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Background notifications for OryvexVPN app updates and important notices"
            }
            nm.createNotificationChannel(ch)
        }

        var resolvedUrl = url?.trim()?.takeIf { it.startsWith("https://") || it.startsWith("http://") }
        val mdLinkRegex = Regex("\\[([^\\]]+)\\]\\((https?://[^\\s)]+)\\)")
        fun stripMd(raw: String): String {
            val out = mdLinkRegex.replace(raw) { m ->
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
        val cleanText = stripMd(text).ifEmpty { cleanTitle }

        val intent = if (resolvedUrl != null) {
            Intent(Intent.ACTION_VIEW, Uri.parse(resolvedUrl)).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
        } else {
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val pi = PendingIntent.getActivity(this, id, intent, flags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val isUpdate = id == NOTIF_ID_UPDATE
        builder
            .setSmallIcon(R.drawable.ic_stat_core)
            .setColor(0xFF0A84FF.toInt())
            .setSubText(if (isUpdate) "Update" else "Notice")
            .setContentTitle(cleanTitle)
            .setContentText(cleanText)
            .setStyle(
                Notification.BigTextStyle()
                    .setBigContentTitle(cleanTitle)
                    .bigText(cleanText),
            )
            .setCategory(Notification.CATEGORY_RECOMMENDATION)
            .setGroup("com.oryvex.oryvexcore.NOTICES")
            .setAutoCancel(true)
            .setContentIntent(pi)
        if (resolvedUrl != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val actionLabel = when {
                resolvedUrl!!.contains("t.me/", ignoreCase = true) -> "Open Telegram"
                isUpdate -> "Download"
                else -> "Open"
            }
            builder.addAction(Notification.Action.Builder(null, actionLabel, pi).build())
        }
        nm.notify(id, builder.build())
    }

    private fun currentVersionName(): String {
        return try {
            val info = packageManager.getPackageInfo(packageName, 0)
            (info.versionName ?: "0.0.0").split("+").first().trim()
        } catch (_: Throwable) {
            "0.0.0"
        }
    }

    private fun isNewer(latest: String, current: String): Boolean {
        val a = latest.split(".").mapNotNull { it.toIntOrNull() }
        val b = current.split(".").mapNotNull { it.toIntOrNull() }
        if (a.isEmpty()) return false
        val len = maxOf(a.size, b.size)
        for (i in 0 until len) {
            val av = a.getOrElse(i) { 0 }
            val bv = b.getOrElse(i) { 0 }
            if (av != bv) return av > bv
        }
        return false
    }

    private fun httpGet(urlStr: String): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 7000
                readTimeout = 7000
                setRequestProperty("User-Agent", "OryvexVPN-Android-Notifier")
                setRequestProperty("Accept", "application/json, text/plain")
            }
            if (conn.responseCode in 200..299) {
                val text = conn.inputStream.bufferedReader().use { it.readText() }
                val low = text.trimStart().lowercase()
                if (low.startsWith("<!doctype html") || low.startsWith("<html") || low.contains("error 1027")) {
                    null
                } else {
                    text
                }
            } else {
                null
            }
        } catch (_: Throwable) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun sha256(s: String): String {
        val bytes = MessageDigest.getInstance("SHA-256").digest(s.toByteArray())
        return bytes.joinToString("") { "%02x".format(it) }
    }

    companion object {
        private const val JOB_ID = 0x0581
        private const val CHANNEL_ID = "oryvex_alerts"
        private const val PREFS_NAME = "oryvex_bg_notifier_prefs"
        private const val KEY_LAST_VERSION = "last_notified_version"
        private const val NOTIF_ID_UPDATE = 4101
        private const val NOTIF_ID_NOTICE_BASE = 4200

        fun schedule(context: Context) {
            try {
                val scheduler = context.getSystemService(JobScheduler::class.java) ?: return
                val comp = ComponentName(context, OryvexUpdateNoticeJobService::class.java)
                val info = JobInfo.Builder(JOB_ID, comp)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPeriodic(1L * 60L * 60L * 1000L) // Check every 6 hours via unified /api/app-sync
                    .setPersisted(false)
                    .build()
                scheduler.schedule(info)
            } catch (_: Throwable) {
                // Best-effort scheduling
            }
        }
    }
}
