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
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Background periodic checker for OryvexVPN app updates (GitHub Releases) and live
 * announcements/notices (https://oryvex.top/notice/notice.txt).
 * Runs even when the user is outside the app or after reboot (via JobScheduler).
 */
class OryvexUpdateNoticeJobService : JobService() {

    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "oryvex-bg-notifier").apply { isDaemon = true }
    }

    override fun onStartJob(params: JobParameters?): Boolean {
        executor.execute {
            try {
                checkForUpdates()
                checkForNotices()
            } catch (_: Throwable) {
                // Silent background check; next periodic window will retry.
            } finally {
                jobFinished(params, false)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true

    private fun checkForUpdates() {
        val body = httpGet("https://oryvex.top/api/release") ?: httpGet("https://api.github.com/repos/TernuxPJ/OryvexVPN/releases/latest") ?: return
        val json = JSONObject(body)
        val tag = json.optString("tag_name", json.optString("tag", "")).trim()
        val htmlUrl = json.optString("html_url", "https://oryvex.top/downloads").trim()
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

    private fun checkForNotices() {
        val types = listOf("error", "warn", "info", "success")
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val bust = System.currentTimeMillis() / 1000L

        for (type in types) {
            val raw = httpGet("https://oryvex.top/notice/$type.txt?cb=$bust") ?: continue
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

        val intent = if (!url.isNullOrBlank()) {
            Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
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
        val notif = builder
            .setSmallIcon(R.drawable.ic_stat_core)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(id, notif)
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
                connectTimeout = 8000
                readTimeout = 8000
                setRequestProperty("User-Agent", "OryvexVPN-Android-Notifier")
                setRequestProperty("Accept", "application/json, text/plain")
            }
            if (conn.responseCode in 200..299) {
                conn.inputStream.bufferedReader().use { it.readText() }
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
        private const val CHANNEL_ID = "oryvex_updates_notices"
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
                    .setPeriodic(60L * 60L * 1000L) // Check every 60 minutes in background
                    .setPersisted(true)
                    .build()
                scheduler.schedule(info)
            } catch (_: Throwable) {
                // Best-effort scheduling
            }
        }
    }
}
