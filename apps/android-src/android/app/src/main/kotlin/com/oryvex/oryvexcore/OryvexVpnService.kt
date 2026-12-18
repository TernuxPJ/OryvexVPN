package com.oryvex.oryvexcore

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.service.quicksettings.TileService
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.Locale
import kotlin.concurrent.thread

/**
 * Runs the OryvexCore binary (packaged as lib/<abi>/liboryvexcore_cli.so, the only place Android
 * lets an app exec from) and, in VPN mode, hands a tun device to hev-socks5-tunnel, which feeds
 * every app's traffic into the core's SOCKS5 port. The app's own uid is left out of the VPN, so
 * the core's connections to the internet never loop back into it.
 */
class OryvexVpnService : VpnService() {

    companion object {
        const val ACTION_START = "com.oryvex.oryvexcore.START"
        const val ACTION_STOP = "com.oryvex.oryvexcore.STOP"
        private const val CHANNEL_ID = "oryvexcore"
        private const val NOTIFICATION_ID = 1819
        private const val CORE_BINARY = "liboryvexcore_cli.so"
        private const val TERM_GRACE_MS = 3000L
        private const val GIVE_UP_MS = 6000L

        @Volatile
        var isConnected: Boolean = false
            private set

        fun requestTileUpdate(ctx: Context) {
            try {
                TileService.requestListeningState(
                    ctx,
                    ComponentName(ctx, OryvexTileService::class.java),
                )
            } catch (_: Throwable) {
            }
        }

        fun start(ctx: Context, req: StartRequest) {
            req.save(ctx)
            val intent = req.toIntent(Intent(ctx, OryvexVpnService::class.java).setAction(ACTION_START))
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(intent) else ctx.startService(intent)
        }

        fun stop(ctx: Context) {
            if (CoreBus.running) CoreBus.markStopping(CoreBus.runId)
            try {
                ctx.startService(Intent(ctx, OryvexVpnService::class.java).setAction(ACTION_STOP))
            } catch (_: Throwable) {
                isConnected = false
                if (CoreBus.running) CoreBus.exit(CoreBus.runId, null)
                requestTileUpdate(ctx)
            }
        }

        /** The core logs "[+] socks5 server listening on 127.0.0.1:1819" once the tunnel serves. */
        fun isReady(line: String, port: Int): Boolean = CoreLines.isSocksReady(line, port)

        private fun formatBytes(bytes: Long): String {
            val units = arrayOf("B", "KiB", "MiB", "GiB", "TiB")
            var value = bytes.coerceAtLeast(0L).toDouble()
            var unit = 0
            while (value >= 1024.0 && unit < units.size - 1) {
                value /= 1024.0
                unit++
            }
            return if (unit == 0) {
                "${bytes.coerceAtLeast(0L)} B"
            } else {
                String.format(Locale.US, "%.1f %s", value, units[unit])
            }
        }

        private fun formatUptime(totalSeconds: Long): String {
            val secs = totalSeconds.coerceAtLeast(0L)
            val days = secs / 86400L
            val hours = (secs % 86400L) / 3600L
            val minutes = (secs % 3600L) / 60L
            val seconds = secs % 60L
            val hms = String.format(Locale.US, "%02d:%02d:%02d", hours, minutes, seconds)
            return if (days > 0L) "${days}d $hms" else hms
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var process: Process? = null
    private var companionProcess: Process? = null
    private var request: StartRequest? = null
    private var tun: ParcelFileDescriptor? = null
    private var tunRunning = false
    private var dnsActive = false
    private var dnsWorker: Thread? = null
    private var dnsPool: ExecutorService? = null
    private var foxActive = false
    private var foxReady = false
    private var foxChecking = false
    private var foxStartedAtMs = 0L
    private var foxLastGateway = ""
    private var foxLastCountry = ""
    private var foxMonitor: Runnable? = null
    private var foxNetworkCallback: ConnectivityManager.NetworkCallback? = null
    private var coreNetworkCallback: ConnectivityManager.NetworkCallback? = null
    private var stopping = false
    private var queued: StartRequest? = null
    private val timers = mutableListOf<Runnable>()

    private fun syncTileState(connected: Boolean) {
        isConnected = connected
        requestTileUpdate(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                queued = null
                shutdown()
            }
            ACTION_START -> {
                goForeground(getString(R.string.status_starting))
                val req = StartRequest.fromIntent(intent)
                when {
                    req == null -> if (process == null && !foxActive && !dnsActive) stopEverything()
                    process != null || foxActive || dnsActive -> {
                        req.save(this)
                        queued = req
                        shutdown()
                    }
                    else -> launch(req)
                }
            }
            else -> {
                goForeground(getString(R.string.status_connecting))
                val last = StartRequest.last(this)
                if (last == null) {
                    if (process == null && !foxActive && !dnsActive) stopEverything()
                } else if (process == null && !foxActive && !dnsActive) {
                    launch(last.copy(vpn = true))
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun launch(req: StartRequest) {
        req.save(this)
        if (req.protocol == "dns") {
            launchDns(req)
            return
        }
        if (req.protocol == "xray" || req.protocol == "shard" || req.protocol == "mitm" || (req.protocol == "snispoof" && req.args.contains("--snispoof-xray"))) {
            launchXray(req)
            return
        }
        if (req.protocol == "astral" && req.args.contains("--astral-mode")) {
            launchAstral(req)
            return
        }
        if (req.protocol == "fox") {
            launchFox(req)
            return
        }
        if (process != null) {
            queued = req
            return
        }
        stopping = false
        request = req
        CoreBus.begin(req.runId)
        syncTileState(false)
        val run = req.runId
        val bin = File(applicationInfo.nativeLibraryDir, CORE_BINARY)
        if (!bin.exists()) {
            CoreBus.line(run, "[gui] the core binary is missing from this build (${bin.path})")
            CoreBus.exit(run, null)
            syncTileState(false)
            stopEverything()
            return
        }

        // Standard non-Xray SNI Spoofing mode on Android uses MASQUE SNI + TLS fragmentation
        // directly in liboryvexcore_cli.so; do not spawn an unrouted liboryvex_snispoof.so sidecar.

        val pb = ProcessBuilder(listOf(bin.absolutePath) + req.args)
            .directory(filesDir)
            .redirectErrorStream(true)
        val bypassBin = File(applicationInfo.nativeLibraryDir, "liboryvex_bypass.so")
        val lyrebirdBin = File(applicationInfo.nativeLibraryDir, "liblyrebird.so")
        pb.environment().apply {
            put("HOME", filesDir.absolutePath)
            put("TMPDIR", cacheDir.absolutePath)
            put("RUST_LOG_STYLE", "never")
            put("NO_COLOR", "1")
            if (bypassBin.exists()) put("ORYVEXCORE_BYPASS_BIN", bypassBin.absolutePath)
            if (lyrebirdBin.exists()) {
                val lp = lyrebirdBin.absolutePath
                put("ORYVEXCORE_TOR_PT_DIR", applicationInfo.nativeLibraryDir)
                put("ORYVEXCORE_TOR_PT", "obfs4=$lp;snowflake=$lp;webtunnel=$lp;meek_lite=$lp;obfs3=$lp;scramblesuit=$lp")
            }
            File(filesDir, "network-config.json").takeIf { it.exists() }?.let {
                put("ORYVEX_NETWORK_CONFIG", it.absolutePath)
            }
            ensureTowixSeedCache()?.let { put("ORYVEX_TOWIX_SEED_CACHE", it.absolutePath) }
        }

        val proc = try {
            pb.start()
        } catch (e: Throwable) {
            CoreBus.line(run, "[gui] could not start the core: ${e.message}")
            CoreBus.exit(run, null)
            syncTileState(false)
            stopEverything()
            return
        }
        process = proc
        if (req.protocol == "bypass" || req.protocol == "veylo") {
            watchCoreNetwork(proc)
        } else {
            try { proc.outputStream.close() } catch (_: Throwable) {}
        }
        CoreBus.line(run, "[gui] started core: oryvexcore ${req.args.joinToString(" ")}")
        updateNotification(getString(R.string.status_connecting))

        thread(name = "oryvexcore-log-$run", isDaemon = true) {
            try {
                proc.inputStream.bufferedReader().forEachLine { line ->
                    CoreBus.line(run, line)
                    if (isReady(line, req.socksPort)) main.post { onTunnelUp(proc) }
                }
            } catch (_: Throwable) {}
            val code = try { proc.waitFor() } catch (_: Throwable) { null }
            main.post { onCoreExit(proc, code) }
        }
    }

    /** Runs the bundled Firefox Account core inside this app process and, if selected, the TUN. */
    private fun launchFox(req: StartRequest) {
        if (foxActive || dnsActive || process != null) {
            queued = req
            shutdown()
            return
        }
        stopping = false
        request = req
        foxActive = true
        foxReady = false
        foxStartedAtMs = System.currentTimeMillis()
        foxLastGateway = ""
        foxLastCountry = ""
        CoreBus.begin(req.runId)
        syncTileState(false)
        CoreBus.line(req.runId, "[*] fox service starting")
        try {
            if (mobile.Mobile.running()) mobile.Mobile.stop()
            FoxBridge.configure(this, req.socksPort)
            mobile.Mobile.start(FoxBridge.dataDir(this).absolutePath, true)
            mobile.Mobile.networkChanged(true)
            mobile.Mobile.connect()
            watchFoxNetwork()
            if (req.vpn) startFoxTunnel(req) else CoreBus.vpn(req.runId, false)
            updateNotification("Fox is connecting")
            watchFox(req)
        } catch (e: Throwable) {
            CoreBus.line(req.runId, "[-] Fox could not start: ${e.message ?: e.javaClass.simpleName}")
            foxActive = false
            foxReady = false
            stopFoxNetwork()
            stopFoxCore()
            CoreBus.exit(req.runId, 1)
            syncTileState(false)
            stopEverything()
        }
    }

    private fun startFoxTunnel(req: StartRequest) {
        TunBridge.ensureAvailable()
        if (prepare(this) != null) error("VPN permission was not granted")
        val mtu = mobile.Mobile.tunMTU().takeIf { it > 0 } ?: 1500
        val config = mobile.Mobile.tunConfig(mtu)
        val builder = Builder()
            .setSession("Fox VPN")
            .setMtu(mtu)
            .addAddress("172.19.0.1", 30)
            .addRoute("0.0.0.0", 0)
            .addDnsServer("172.19.0.2")
            .addAddress("fdfe:dcba:9876::1", 126)
            .addRoute("::", 0)
        try {
            builder.addDisallowedApplication(packageName)
        } catch (_: Throwable) {}
        if (req.protocol == "veylo" && req.veyloBypassApps.isNotEmpty()) {
            for (pkg in req.veyloBypassApps) {
                try { builder.addDisallowedApplication(pkg) } catch (_: Throwable) {}
            }
        }
        if (Build.VERSION.SDK_INT >= 29) builder.setMetered(false)
        builder.setConfigureIntent(openAppIntent())
        val pfd = builder.establish() ?: error("Android could not open the VPN interface")
        tun = pfd
        try {
            TunBridge.start(config, pfd.fd)
            tunRunning = true
            CoreBus.line(req.runId, "[gui] Fox VPN up: device traffic is routed through Fox")
            CoreBus.vpn(req.runId, true)
            updateNotification("Fox VPN is connecting")
        } catch (e: Throwable) {
            closeTun(req.runId)
            throw e
        }
    }

    private fun watchFox(req: StartRequest) {
        foxMonitor?.let(main::removeCallbacks)
        val poll = object : Runnable {
            override fun run() {
                if (!foxActive || request?.runId != req.runId) return
                if (foxChecking) {
                    main.postDelayed(this, 1000)
                    return
                }
                if (!mobile.Mobile.running()) {
                    failFox(req.runId, "Fox core stopped")
                    return
                }
                foxChecking = true
                thread(name = "fox-status-${req.runId}", isDaemon = true) {
                    val status = try { FoxBridge.status(this@OryvexVpnService) } catch (_: Throwable) { null }
                    main.post {
                        foxChecking = false
                        if (!foxActive || request?.runId != req.runId) return@post
                        if (status != null) {
                            val state = status.optJSONObject("state")
                            val phase = state?.optString("phase", "").orEmpty()
                            val pending = status.optBoolean("connect_pending")
                            if ((phase == "waiting" || phase == "error") && !pending) {
                                val message = state?.optString("message").orEmpty()
                                failFox(
                                    req.runId,
                                    message.ifBlank { "Fox could not connect. Select Fox in Route and add your account." },
                                )
                                return@post
                            }
                            val proxy = status.optJSONObject("proxy")
                            if (phase == "running" && proxy != null && !pending) {
                                if (!foxReady) {
                                    foxReady = true
                                    foxStartedAtMs = System.currentTimeMillis()
                                    CoreBus.line(req.runId, "[+] socks5 server listening on 127.0.0.1:${req.socksPort}")
                                    syncTileState(true)
                                }
                                val exit = status.optJSONObject("exit")
                                val traffic = status.optJSONObject("traffic")

                                val ipv4 = exit?.optString("ipv4", "")?.trim().orEmpty()
                                val upstream = proxy.optString("upstream", "").trim()
                                val gw = ipv4.ifEmpty { upstream }
                                if (gw.isNotEmpty() && gw != foxLastGateway) {
                                    foxLastGateway = gw
                                    CoreBus.line(req.runId, "[+] using fox gateway $gw")
                                }

                                val isIso2: (String) -> Boolean = { s ->
                                    s.length == 2 && s.all(Char::isLetter) &&
                                        !s.equals("xx", true) && !s.equals("t1", true)
                                }
                                // Prefer the active Fox server's own country (proxy.country_code / selection)
                                // over exit.country_code, because external exit probes often misclassify
                                // European/German Cloudflare/Mozilla proxy IPs as US.
                                val cc = listOf(
                                    proxy.optString("country_code", "").trim(),
                                    status.optString("selection", "").trim(),
                                    exit?.optString("country_code", "")?.trim().orEmpty(),
                                    try { mobile.Mobile.exitCountry().trim() } catch (_: Throwable) { "" },
                                ).firstOrNull(isIso2)?.lowercase(Locale.US).orEmpty()

                                val cName = proxy.optString("country", "").trim().takeIf { it.isNotEmpty() }
                                    ?: exit?.optString("country", "")?.trim().orEmpty()

                                if (cc.length == 2 && cc != foxLastCountry) {
                                    foxLastCountry = cc
                                    val suffix = if (cName.isNotEmpty()) " ($cName)" else ""
                                    CoreBus.line(req.runId, "[+] connected country ${cc.uppercase(Locale.US)}$suffix")
                                    updateNotification("Fox VPN connected · ${cc.uppercase(Locale.US)}")
                                } else if (foxLastCountry.isEmpty()) {
                                    updateNotification("Fox VPN connected")
                                }

                                val upBytes = (traffic?.optLong("up") ?: 0L) + (traffic?.optLong("direct_up") ?: 0L)
                                val downBytes = (traffic?.optLong("down") ?: 0L) + (traffic?.optLong("direct_down") ?: 0L)
                                val upRate = traffic?.optLong("up_rate") ?: 0L
                                val downRate = traffic?.optLong("down_rate") ?: 0L
                                val elapsedSecs = ((System.currentTimeMillis() - foxStartedAtMs).coerceAtLeast(0L)) / 1000L
                                val uptimeStr = formatUptime(elapsedSecs)
                                CoreBus.line(
                                    req.runId,
                                    "[=] up ${formatBytes(upBytes)} down ${formatBytes(downBytes)} uptime $uptimeStr bytes $upBytes $downBytes rate $upRate $downRate",
                                )
                            }
                        }
                        main.postDelayed(this, 2000)
                    }
                }
            }
        }
        foxMonitor = poll
        main.postDelayed(poll, 1000)
    }

    /** Keep the Fox core on Android's real network when Wi-Fi/mobile data changes. */
    private fun watchFoxNetwork() {
        if (foxNetworkCallback != null) return
        val connectivity = getSystemService(ConnectivityManager::class.java)
        val callback = object : ConnectivityManager.NetworkCallback() {
            private var current: Network? = null

            override fun onAvailable(network: Network) {
                val caps = connectivity.getNetworkCapabilities(network)
                if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true) return
                val changed = current != network
                current = network
                try { setUnderlyingNetworks(arrayOf(network)) } catch (_: Throwable) {}
                if (changed) mobile.Mobile.networkChanged(true)
            }

            override fun onLost(network: Network) {
                if (current != network) return
                current = null
                try { setUnderlyingNetworks(null) } catch (_: Throwable) {}
                mobile.Mobile.networkChanged(false)
            }
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val request = NetworkRequest.Builder()
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    .build()
                connectivity.registerBestMatchingNetworkCallback(request, callback, main)
            } else {
                connectivity.registerDefaultNetworkCallback(callback)
            }
            foxNetworkCallback = callback
        } catch (_: Throwable) {
        }
    }

    /** Keep Bypass / core bound to Android's active network and send NET-CHANGED on Wi-Fi <-> 4G/5G switch. */
    private fun watchCoreNetwork(proc: Process) {
        stopCoreNetwork()
        val connectivity = getSystemService(ConnectivityManager::class.java) ?: return
        val callback = object : ConnectivityManager.NetworkCallback() {
            private var current: Network? = null

            override fun onAvailable(network: Network) {
                val caps = connectivity.getNetworkCapabilities(network)
                if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true) return
                val changed = current != null && current != network
                current = network
                try { setUnderlyingNetworks(arrayOf(network)) } catch (_: Throwable) {}
                if (changed) {
                    val activeRun = request?.runId ?: 0L
                    if (activeRun > 0L) {
                        CoreBus.line(activeRun, "[*] network changed; rebinding active tunnel")
                    }
                    try {
                        proc.outputStream.write("NET-CHANGED\n".toByteArray())
                        proc.outputStream.flush()
                    } catch (_: Throwable) {}
                }
            }

            override fun onLost(network: Network) {
                if (current != network) return
                current = null
                try { setUnderlyingNetworks(null) } catch (_: Throwable) {}
            }
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val request = NetworkRequest.Builder()
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    .build()
                connectivity.registerBestMatchingNetworkCallback(request, callback, main)
            } else {
                connectivity.registerDefaultNetworkCallback(callback)
            }
            coreNetworkCallback = callback
        } catch (_: Throwable) {}
    }

    private fun stopCoreNetwork() {
        val callback = coreNetworkCallback ?: return
        coreNetworkCallback = null
        try {
            getSystemService(ConnectivityManager::class.java)?.unregisterNetworkCallback(callback)
        } catch (_: Throwable) {}
    }

    private fun stopFoxNetwork() {
        val callback = foxNetworkCallback ?: return
        foxNetworkCallback = null
        try {
            getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(callback)
        } catch (_: Throwable) {}
    }

    private fun failFox(run: Long, message: String) {
        if (!foxActive || request?.runId != run) return
        CoreBus.line(run, "[-] $message")
        shutdownFox()
    }

    private fun stopFoxCore() {
        try { TunBridge.stop() } catch (_: Throwable) {}
        try { mobile.Mobile.stopTun() } catch (_: Throwable) {}
        try { mobile.Mobile.setOn(false) } catch (_: Throwable) {}
        try { mobile.Mobile.stop() } catch (_: Throwable) {}
    }

    private fun onTunnelUp(proc: Process) {
        if (proc !== process || stopping) return
        updateNotification(getString(R.string.status_connected))
        val req = request ?: return
        if (req.vpn && !tunRunning) {
            startTun(req)
        } else if (!req.vpn) {
            syncTileState(true)
        }
    }

    private fun startTun(req: StartRequest) {
        val run = req.runId
        if (!TunBridge.available) {
            CoreBus.vpn(run, false, "This build has no VPN engine, so it runs as a proxy only.")
            syncTileState(false)
            return
        }
        val isBypass = req.protocol == "bypass" || req.protocol == "veylo"
        val isTcpOnly = req.protocol == "astral" || req.protocol == "umbra" || req.protocol == "fox" || req.protocol == "tor" || req.protocol == "mitm"
        val useFakeDns = req.fakeDns || isBypass || isTcpOnly
        val mtu = if (isBypass || isTcpOnly) 1500 else 8500
        val builder = Builder()
            .setSession("OryvexVPN")
            .setMtu(mtu)
            .addAddress("198.18.0.1", 32)
            .addRoute("0.0.0.0", 0)
            .addDnsServer(if (useFakeDns) "198.18.0.2" else "1.1.1.1")
        if (!useFakeDns) {
            builder.addDnsServer("8.8.8.8")
        }
        if (req.ipv6) {
            builder.addAddress("fc00::1", 128).addRoute("::", 0)
        }
        try {
            builder.addDisallowedApplication(packageName)
        } catch (_: Throwable) {}
        if (req.protocol == "veylo" && req.veyloBypassApps.isNotEmpty()) {
            for (pkg in req.veyloBypassApps) {
                try { builder.addDisallowedApplication(pkg) } catch (_: Throwable) {}
            }
        }
        if (Build.VERSION.SDK_INT >= 29) builder.setMetered(false)
        builder.setConfigureIntent(openAppIntent())

        val pfd = try {
            builder.establish()
        } catch (e: Throwable) {
            CoreBus.vpn(run, false, "Could not open the VPN: ${e.message}")
            syncTileState(false)
            return
        }
        if (pfd == null) {
            CoreBus.vpn(run, false, "VPN permission was revoked. Connect again to grant it.")
            syncTileState(false)
            return
        }
        tun = pfd

        try {
            val config = File(cacheDir, "tun2socks.yml")
            config.writeText(hevConfig(req))
            TunBridge.start(config.absolutePath, pfd.fd)
            tunRunning = true
            CoreBus.line(run, "[gui] VPN up: all device traffic now goes through the core")
            CoreBus.vpn(run, true)
            updateNotification(getString(R.string.status_vpn))
            syncTileState(true)
        } catch (e: Throwable) {
            CoreBus.vpn(run, false, "The VPN engine failed: ${e.message}")
            closeTun(run)
            syncTileState(false)
        }
    }

    private fun hevConfig(req: StartRequest): String = buildString {
        val isBypass = req.protocol == "bypass" || req.protocol == "veylo"
        val isTcpOnly = req.protocol == "astral" || req.protocol == "umbra" || req.protocol == "fox" || req.protocol == "tor" || req.protocol == "mitm"
        val useFakeDns = req.fakeDns || isBypass || isTcpOnly
        val mtu = if (isBypass || isTcpOnly) 1500 else 8500
        appendLine("tunnel:")
        appendLine("  mtu: $mtu")
        appendLine("  ipv4: 198.18.0.1")
        if (req.ipv6) appendLine("  ipv6: 'fc00::1'")
        appendLine("socks5:")
        appendLine("  port: ${req.socksPort}")
        appendLine("  address: 127.0.0.1")
        // Always use RFC 1928 UDP ASSOCIATE ('udp', cmd 0x03).
        // hev-socks5-tunnel's 'tcp' mode sends proprietary cmd 0x05 (UDP-in-TCP), which
        // Astral/Psiphon/Tor reject ("command was 0x05, not 0x01 or 0x03"), breaking Chrome.
        appendLine("  udp: 'udp'")
        if (useFakeDns) {
            appendLine("mapdns:")
            appendLine("  address: 198.18.0.2")
            appendLine("  port: 53")
            appendLine("  network: 100.64.0.0")
            appendLine("  netmask: 255.192.0.0")
            appendLine("  cache-size: 10000")
        }
        appendLine("misc:")
        appendLine("  task-stack-size: 81920")
        appendLine("  connect-timeout: 5000")
        appendLine("  read-write-timeout: 60000")
        appendLine("  log-level: warn")
    }

    private fun closeTun(run: Long) {
        stopCoreNetwork()
        if (tunRunning) {
            TunBridge.stop()
            tunRunning = false
        }
        if (foxActive) {
            try { mobile.Mobile.stopTun() } catch (_: Throwable) {}
        }
        try { tun?.close() } catch (_: Throwable) {}
        tun = null
        if (CoreBus.vpnUp) CoreBus.vpn(run, false)
    }

    private fun shutdown() {
        if (dnsActive) {
            shutdownDns()
            return
        }
        if (foxActive) {
            shutdownFox()
            return
        }
        val proc = process
        val run = request?.runId ?: CoreBus.runId
        if (proc == null) {
            stopping = true
            try { companionProcess?.destroyForcibly() } catch (_: Throwable) {}
            companionProcess = null
            killOrphanedAstralChildren()
            closeTun(run)
            if (CoreBus.running) CoreBus.exit(run, null)
            syncTileState(false)
            val next = queued
            queued = null
            if (next != null) launch(next) else stopEverything()
            return
        }
        if (stopping) return
        stopping = true
        CoreBus.stopping = true
        syncTileState(false)
        updateNotification(getString(R.string.status_stopping))
        closeTun(run)
        try { companionProcess?.destroyForcibly() } catch (_: Throwable) {}
        companionProcess = null
        try { proc.destroy() } catch (_: Throwable) {}
        killOrphanedAstralChildren()

        schedule(TERM_GRACE_MS) {
            if (process === proc) forceKill(proc)
        }
        schedule(GIVE_UP_MS) {
            if (process === proc) {
                CoreBus.line(run, "[gui] the core did not exit in time; it was killed")
                onCoreExit(proc, null)
            }
        }
    }

    /** Launches bundled liboryvex_astral.so (optionally chained over liboryvexcore_cli.so) into the whole-device TUN. */
    @Volatile private var aetherSigsysBlocked = false

    private fun launchAstral(req: StartRequest) {
        if (process != null || foxActive || dnsActive) {
            queued = req
            shutdown()
            return
        }
        stopping = false
        request = req
        CoreBus.begin(req.runId)
        syncTileState(false)
        val run = req.runId
        val nativeDir = File(applicationInfo.nativeLibraryDir)
        val aetherBin = File(nativeDir, "liboryvex_aether.so")
        val psiphonBin = File(nativeDir, "libpsiphon_tunnel_core.so")
        val astralBin = File(nativeDir, "liboryvex_astral.so")

        fun extractFlag(flag: String): String {
            val idx = req.args.indexOf(flag)
            return if (idx >= 0 && idx + 1 < req.args.size) req.args[idx + 1] else ""
        }
        val mode = extractFlag("--astral-mode").ifEmpty { "chain" }
        val country = extractFlag("--astral-country")
        val dataDir = extractFlag("--astral-data-dir").ifEmpty { File(filesDir, "astral").absolutePath }
        val carrierPort = extractFlag("--astral-carrier-port").toIntOrNull() ?: 0
        val aCarrier = extractFlag("--astral-carrier").let { if (it.isEmpty() || it == "auto") "masque" else it }
        val aTransport = extractFlag("--astral-transport").ifEmpty { "h2" }
        val aSni = extractFlag("--astral-sni").ifEmpty { "chatgpt.com" }
        val aScan = extractFlag("--astral-scan").ifEmpty { "balanced" }
        val aIp = extractFlag("--astral-ip").ifEmpty { "v4" }
        val aFrag = extractFlag("--astral-fragment") != "0"
        val aFragSize = extractFlag("--astral-fragment-size").ifEmpty { "8-16" }
        val aFragDelay = extractFlag("--astral-fragment-delay").ifEmpty { "2-10" }
        val aNoize = extractFlag("--astral-noize").ifEmpty { "auto" }
        val aCoreTransport = extractFlag("--astral-core-transport").ifEmpty { "auto" }
        val aCdnSets = extractFlag("--astral-cdn-sets")
        val aRelay = extractFlag("--astral-relay-url")
        val stripFlags = setOf(
            "--astral-mode", "--astral-country", "--astral-data-dir", "--astral-carrier-port",
            "--astral-carrier", "--astral-transport", "--astral-sni", "--astral-scan",
            "--astral-ip", "--astral-fragment", "--astral-fragment-size", "--astral-fragment-delay",
            "--astral-noize", "--astral-core-transport", "--astral-cdn-sets", "--astral-relay-url"
        )

        // Prefer bundled Aether + Psiphon tunnel core whenever present (uses fresh
        // psiphon_servers.dat and connects in ~3s). Falls back to liboryvex_astral.so
        // on ABIs without Aether (e.g. armeabi-v7a).
        val canUseLinuxAether = android.os.Build.VERSION.SDK_INT >= 30 && !aetherSigsysBlocked
        if (!canUseLinuxAether && aetherBin.exists()) {
            CoreBus.line(run, "[*] astral: Android API ${android.os.Build.VERSION.SDK_INT} — using native Android NDK Astral Core (seccomp-safe)")
        }
        if (canUseLinuxAether && aetherBin.exists() && psiphonBin.exists()) {
            updateNotification("Astral Core · ${country.ifEmpty { "Auto" }}")
            thread(name = "oryvex-astral-pulse-$run", isDaemon = true) {
                try {
                    killOrphanedAstralChildren()
                    val dataFolder = File(dataDir).apply { mkdirs() }
                    // Prune old per-run BoltDB dirs (ignore any still-locked dir from an exiting child).
                    dataFolder.listFiles()?.forEach { f ->
                        if (f.isDirectory && f.name.startsWith("store-run-")) {
                            runCatching { f.deleteRecursively() }
                        }
                    }
                    val storeDir = File(dataFolder, "store-run-$run").apply { mkdirs() }
                    syncAetherCache(dataFolder, storeDir)
                    val entriesFile = File(dataFolder, "psiphon_entries.txt")
                    if (!entriesFile.exists() || entriesFile.length() < 1000L) {
                        runCatching {
                            val raw = assets.open("psiphon_servers.dat").use { it.readBytes() }
                            val inf = java.util.zip.Inflater()
                            inf.setInput(raw)
                            val baos = java.io.ByteArrayOutputStream()
                            val buf = ByteArray(8192)
                            while (!inf.finished()) {
                                val n = inf.inflate(buf)
                                if (n <= 0) break
                                baos.write(buf, 0, n)
                            }
                            inf.end()
                            val json = org.json.JSONObject(baos.toString("UTF-8"))
                            val lines = json.getString("data").lines().filter { it.isNotBlank() }
                            if (lines.size >= 20) entriesFile.writeText(lines.joinToString("\n"))
                        }
                    }
                    val bindPort = if (mode == "chain" && carrierPort > 0) carrierPort else req.socksPort
                    val httpPort = req.socksPort + 1
                    val cmd = mutableListOf(aetherBin.absolutePath, "--bind", "127.0.0.1:$bindPort")
                    if (mode != "only") {
                        val coreProto = when {
                            aCarrier == "wg-over-masque" -> "gool"
                            mode == "reverse" && aCarrier == "wg" -> "masque"
                            else -> aCarrier
                        }
                        val effectiveAScan = if (aScan == "balanced") "turbo" else aScan
                        cmd.addAll(listOf("--protocol", coreProto, "--scan", effectiveAScan, "--ip", aIp))
                        val masqueOverH2 = aTransport == "h2" || mode == "reverse" || aFrag
                        if (coreProto == "masque" || coreProto == "gool" || coreProto == "mim") {
                            cmd.addAll(listOf("--masque-sni", aSni))
                            if (masqueOverH2) cmd.add("--h2")
                            if (aFrag) cmd.addAll(listOf("--fragment", "--fragment-size", aFragSize, "--fragment-delay", aFragDelay))
                            if (!masqueOverH2 && aNoize != "auto") cmd.addAll(listOf("--noize", aNoize))
                        } else if (aNoize != "auto") {
                            cmd.addAll(listOf("--noize", aNoize))
                        }
                        cmd.add("--quick-reconnect")
                    }
                    when (mode) {
                        "only" -> cmd.addAll(listOf("--psiphon-only", "--psiphon-http", "127.0.0.1:$httpPort"))
                        "reverse" -> cmd.addAll(listOf("--psiphon-reverse", "--psiphon-bind", "127.0.0.1:0", "--http-proxy", "127.0.0.1:$httpPort"))
                        else -> cmd.addAll(listOf("--psiphon", "--psiphon-bind", "127.0.0.1:${req.socksPort}", "--psiphon-http", "127.0.0.1:$httpPort"))
                    }
                    cmd.addAll(listOf("--psiphon-mode", aCoreTransport))
                    if (aCoreTransport != "direct" && aCdnSets.isNotEmpty()) {
                        cmd.addAll(listOf("--psiphon-cdn-sets", aCdnSets))
                    }
                    if (country.length == 2) cmd.addAll(listOf("--psiphon-region", country))
                    if (entriesFile.exists() && entriesFile.length() > 1000L) {
                        cmd.addAll(listOf("--psiphon-server-entries", entriesFile.absolutePath))
                    }
                    cmd.addAll(listOf("--stats", "--stats-secs", "2", "--log-level", "info"))

                    CoreBus.line(run, "[*] astral: starting Astral Engine (${if (mode == "only") "Direct" else aCarrier.uppercase()} · ${country.ifEmpty { "Auto" }})")
                    if (aRelay.isNotEmpty()) CoreBus.line(run, "[*] astral: optional Cloudflare Relay active")

                    val pb = ProcessBuilder(cmd).directory(storeDir).redirectErrorStream(true)
                    val env = pb.environment()
                    env["AETHER_PSIPHON_BIN"] = psiphonBin.absolutePath
                    env["AETHER_PSIPHON_DIR"] = storeDir.absolutePath
                    val lyrebirdBin = File(nativeDir, "liblyrebird.so")
                    if (lyrebirdBin.exists()) env["AETHER_LYREBIRD_BIN"] = lyrebirdBin.absolutePath
                    env["HOME"] = storeDir.absolutePath
                    env["XDG_DATA_HOME"] = storeDir.absolutePath
                    env["TMPDIR"] = cacheDir.absolutePath
                    env["NO_COLOR"] = "1"
                    env["RUST_LOG_STYLE"] = "never"
                    File(filesDir, "network-config.json").takeIf { it.exists() }?.let {
                        env["ORYVEX_NETWORK_CONFIG"] = it.absolutePath
                    }

                    val proc = pb.start()
                    try { proc.outputStream.close() } catch (_: Throwable) {}
                    main.post {
                        process = proc
                        watchCoreNetwork(proc)
                    }
                    val tunSignaled = java.util.concurrent.atomic.AtomicBoolean(false)
                    val astralReportedReady = java.util.concurrent.atomic.AtomicBoolean(false)
                    val astralLastCoreStatsMs = java.util.concurrent.atomic.AtomicLong(0L)
                    val targetPortRe = Regex(":${req.socksPort}(?:\\D|$)")
                    fun probePortOpen(port: Int): Boolean = runCatching {
                        java.net.Socket().use { s -> s.connect(java.net.InetSocketAddress("127.0.0.1", port), 350) }
                        true
                    }.getOrDefault(false)
                    fun probeAstralTraffic(attempt: Int): Long? {
                        val urls = arrayOf(
                            "http://cp.cloudflare.com/generate_204",
                            "http://connectivitycheck.gstatic.com/generate_204",
                            "http://1.1.1.1/cdn-cgi/trace"
                        )
                        // Prefer local HTTP proxy (remote DNS inside Psiphon tunnel — identical to OryvexPulse)
                        if (probePortOpen(httpPort)) {
                            val t0 = System.currentTimeMillis()
                            val ok = runCatching {
                                val proxy = java.net.Proxy(java.net.Proxy.Type.HTTP, java.net.InetSocketAddress("127.0.0.1", httpPort))
                                val conn = (java.net.URL(urls[attempt % urls.size]).openConnection(proxy) as java.net.HttpURLConnection).apply {
                                    connectTimeout = 5000
                                    readTimeout = 5000
                                    instanceFollowRedirects = false
                                    requestMethod = "GET"
                                }
                                val code = conn.responseCode
                                conn.disconnect()
                                code in 200..399
                            }.getOrDefault(false)
                            if (ok) return (System.currentTimeMillis() - t0).coerceIn(1L, 9999L)
                        }
                        // Fallback: direct IP probe through SOCKS5 (avoids local DNS lookup)
                        val t1 = System.currentTimeMillis()
                        val socksOk = runCatching {
                            val proxy = java.net.Proxy(java.net.Proxy.Type.SOCKS, java.net.InetSocketAddress("127.0.0.1", req.socksPort))
                            val conn = (java.net.URL("http://1.1.1.1/cdn-cgi/trace").openConnection(proxy) as java.net.HttpURLConnection).apply {
                                connectTimeout = 5000
                                readTimeout = 5000
                                instanceFollowRedirects = false
                                requestMethod = "GET"
                            }
                            val code = conn.responseCode
                            conn.disconnect()
                            code in 200..399
                        }.getOrDefault(false)
                        return if (socksOk) (System.currentTimeMillis() - t1).coerceIn(1L, 9999L) else null
                    }
                    thread(name = "oryvex-astral-probe-$run", isDaemon = true) {
                        try {
                            Thread.sleep(2000)
                            val deadline = System.currentTimeMillis() + 115_000L
                            var attempt = 0
                            while (!tunSignaled.get() && !stopping && proc.isAlive && System.currentTimeMillis() < deadline) {
                                if (astralReportedReady.get() || probePortOpen(httpPort) || probePortOpen(req.socksPort)) {
                                    val rttMs = probeAstralTraffic(attempt)
                                    if (rttMs != null) {
                                        if (tunSignaled.compareAndSet(false, true)) {
                                            CoreBus.line(run, "[+] astral traffic verified ($rttMs ms)")
                                            CoreBus.line(run, "[+] socks5 server listening on 127.0.0.1:${req.socksPort}")
                                            startAstralUidStatsThread(run, proc, astralLastCoreStatsMs)
                                            main.post {
                                                if (process === proc && !stopping) onTunnelUp(proc)
                                            }
                                        }
                                        break
                                    }
                                    attempt++
                                }
                                Thread.sleep(1200)
                            }
                        } catch (_: Throwable) {}
                    }
                    val reader = proc.inputStream.bufferedReader()
                    while (true) {
                        val line = try {
                            reader.readLine()
                        } catch (ioe: java.io.InterruptedIOException) {
                            if (stopping || !proc.isAlive) break
                            continue
                        } catch (ioe: java.io.IOException) {
                            val msg = (ioe.message ?: "").lowercase()
                            if (!stopping && proc.isAlive && msg.contains("interrupted")) {
                                continue
                            }
                            break
                        } ?: break
                        val clean = line
                            .replace("Aether v", "Astral Engine v")
                            .replace("aether::", "astral::")
                            .replace(" aether]", " astral]")
                            .replace("Psiphon", "Astral")
                            .replace("psiphon", "astral")
                        if (clean.trimStart().startsWith("[=] up ")) {
                            astralLastCoreStatsMs.set(System.currentTimeMillis())
                        }
                        CoreBus.line(run, clean)
                        val low = line.lowercase()
                        val matchesTargetPort = !low.contains("http proxy") && targetPortRe.containsMatchIn(low)
                        val isAstralReady =
                            low.contains("psiphon is ready") ||
                            low.contains("astral is ready") ||
                            (matchesTargetPort && (low.contains("listening on") || low.contains("is ready") || low.contains("socks5")))
                        if (isAstralReady) {
                            astralReportedReady.set(true)
                        }
                        val isExitVerified = low.contains("through the tunnel exit:")
                        if (!tunSignaled.get() && isExitVerified) {
                            if (tunSignaled.compareAndSet(false, true)) {
                                CoreBus.line(run, "[+] socks5 server listening on 127.0.0.1:${req.socksPort}")
                                startAstralUidStatsThread(run, proc, astralLastCoreStatsMs)
                                main.post {
                                    if (process === proc && !stopping) onTunnelUp(proc)
                                }
                            }
                        }
                    }
                    val code = try { proc.waitFor() } catch (_: Throwable) { null }
                    if (code == 159) {
                        aetherSigsysBlocked = true
                        CoreBus.line(run, "[!] astral: seccomp SIGSYS (159) detected — switching next attempt to native Android NDK Astral Core")
                    }
                    syncAetherCache(storeDir, dataFolder)
                    killOrphanedAstralChildren()
                    main.post { onCoreExit(proc, code) }
                } catch (e: Throwable) {
                    main.post {
                        if (!stopping) {
                            CoreBus.line(run, "[-] astral: engine error (${e.message})")
                        }
                        if (process != null) {
                            onCoreExit(process!!, 1)
                        } else {
                            CoreBus.exit(run, 1)
                            stopEverything()
                        }
                    }
                }
            }
            return
        }

        if (!astralBin.exists()) {
            CoreBus.line(run, "[-] astral: liboryvex_astral.so is not bundled in this APK build")
            CoreBus.exit(run, 1)
            stopEverything()
            return
        }
        val carrierArgs = mutableListOf<String>()
        var i = 0
        while (i < req.args.size) {
            if (stripFlags.contains(req.args[i])) {
                i += 2
            } else {
                carrierArgs.add(req.args[i])
                i += 1
            }
        }

        updateNotification("Astral Core · ${country.ifEmpty { "Auto" }}")
        thread(name = "oryvex-astral-boot-$run", isDaemon = true) {
            val astralDataFolder = File(dataDir).apply { mkdirs() }
            astralDataFolder.listFiles()?.forEach { f ->
                if (f.isDirectory && f.name.startsWith("store-run-")) {
                    runCatching { f.deleteRecursively() }
                }
            }
            val astralRunStore = File(astralDataFolder, "store-run-$run").apply { mkdirs() }

            // Always unpack signed psiphon_servers.dat into psiphon_entries.txt for instant bootstrap.
            val entriesFile = File(astralDataFolder, "psiphon_entries.txt")
            if (!entriesFile.exists() || entriesFile.length() < 1000L) {
                runCatching {
                    val raw = assets.open("psiphon_servers.dat").use { it.readBytes() }
                    val inf = java.util.zip.Inflater()
                    inf.setInput(raw)
                    val baos = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(8192)
                    while (!inf.finished()) {
                        val n = inf.inflate(buf)
                        if (n <= 0) break
                        baos.write(buf, 0, n)
                    }
                    inf.end()
                    val json = org.json.JSONObject(baos.toString("UTF-8"))
                    val lines = json.getString("data").lines().filter { it.isNotBlank() }
                    if (lines.size >= 20) entriesFile.writeText(lines.joinToString("\n"))
                }
            }

            fun buildAstralCmd(listenPort: Int, upstreamAddr: String?): MutableList<String> {
                val cmd = mutableListOf(
                    astralBin.absolutePath,
                    "--listen", "127.0.0.1:$listenPort",
                    "--data-dir", astralRunStore.absolutePath,
                    "--mode", aCoreTransport
                )
                if (psiphonBin.exists()) {
                    cmd.addAll(listOf("--psiphon-bin", psiphonBin.absolutePath))
                }
                if (entriesFile.exists() && entriesFile.length() > 1000L) {
                    cmd.addAll(listOf("--server-entries", entriesFile.absolutePath))
                }
                if (aCoreTransport != "direct" && aCdnSets.isNotEmpty()) {
                    cmd.addAll(listOf("--cdn-sets", aCdnSets))
                }
                if (!upstreamAddr.isNullOrEmpty()) {
                    cmd.addAll(listOf("--upstream", upstreamAddr))
                }
                if (country.isNotEmpty()) {
                    cmd.addAll(listOf("--country", country))
                }
                return cmd
            }

            // REVERSE MODE: Start Astral/Psiphon FIRST on carrierPort, then dial OryvexCore (H2) through it.
            if (mode == "reverse" && carrierPort > 0 && carrierArgs.isNotEmpty()) {
                val coreBin = File(applicationInfo.nativeLibraryDir, "liboryvexcore_cli.so")
                if (!coreBin.exists()) {
                    main.post {
                        CoreBus.line(run, "[-] astral: carrier core binary missing")
                        CoreBus.exit(run, 1)
                        stopEverything()
                    }
                    return@thread
                }
                CoreBus.line(run, "[*] astral: starting Reverse Astral Core first (${country.ifEmpty { "Auto" }})")
                val aCmd = buildAstralCmd(carrierPort, null)
                val astralProc = try {
                    val apb = ProcessBuilder(aCmd)
                        .directory(astralRunStore)
                        .redirectErrorStream(true)
                    apb.environment().apply {
                        put("HOME", astralRunStore.absolutePath)
                        put("TMPDIR", cacheDir.absolutePath)
                        if (psiphonBin.exists()) put("ASTRAL_PSIPHON_BIN", psiphonBin.absolutePath)
                    }
                    apb.start()
                } catch (e: Throwable) {
                    main.post {
                        CoreBus.line(run, "[-] astral: failed to launch Reverse Astral Core (${e.message})")
                        CoreBus.exit(run, 1)
                        stopEverything()
                    }
                    return@thread
                }
                companionProcess = astralProc
                val astralReady = java.util.concurrent.atomic.AtomicBoolean(false)
                val astralExited = java.util.concurrent.atomic.AtomicBoolean(false)
                thread(name = "oryvex-astral-rev-$run", isDaemon = true) {
                    try {
                        astralProc.inputStream.bufferedReader().forEachLine { line ->
                            val trimmed = line.trimStart()
                            if (trimmed.startsWith("{\"data\":") && trimmed.contains("\"noticeType\":")) {
                                return@forEachLine
                            }
                            CoreBus.line(run, line)
                            if (line.contains("astral core tunnel ready")) {
                                astralReady.set(true)
                            }
                        }
                    } catch (_: Throwable) {}
                    astralExited.set(true)
                    if (!stopping && companionProcess === astralProc) {
                        CoreBus.line(run, "[-] astral: inner Astral Core exited unexpectedly")
                        main.post {
                            val active = process
                            if (active != null && !stopping && companionProcess === astralProc) {
                                try { active.destroyForcibly() } catch (_: Throwable) {}
                            }
                        }
                    }
                }
                val aDeadline = System.currentTimeMillis() + 120_000L
                var revUp = false
                while (System.currentTimeMillis() < aDeadline && !stopping && !astralExited.get()) {
                    if (astralReady.get()) {
                        try {
                            java.net.Socket().use { s ->
                                s.connect(InetSocketAddress("127.0.0.1", carrierPort), 400)
                            }
                            revUp = true
                            break
                        } catch (_: Throwable) {}
                    }
                    try { Thread.sleep(350L) } catch (_: Throwable) {}
                }
                if (!revUp || stopping) {
                    try { astralProc.destroyForcibly() } catch (_: Throwable) {}
                    companionProcess = null
                    if (!stopping) {
                        main.post {
                            CoreBus.line(run, "[-] astral: Reverse Astral Core did not become ready")
                            CoreBus.exit(run, 1)
                            stopEverything()
                        }
                    }
                    return@thread
                }

                CoreBus.line(run, "[*] astral: dialling tunnel through Astral Core on 127.0.0.1:$carrierPort")
                val cCmd = mutableListOf(coreBin.absolutePath)
                cCmd.addAll(carrierArgs)
                cCmd.addAll(listOf("--upstream", "socks5://127.0.0.1:$carrierPort"))
                val proc = try {
                    val cpb = ProcessBuilder(cCmd)
                        .directory(filesDir)
                        .redirectErrorStream(true)
                    cpb.environment().apply {
                        put("HOME", filesDir.absolutePath)
                        put("TMPDIR", cacheDir.absolutePath)
                        put("RUST_LOG_STYLE", "never")
                        put("NO_COLOR", "1")
                        File(filesDir, "network-config.json").takeIf { it.exists() }?.let {
                            put("ORYVEX_NETWORK_CONFIG", it.absolutePath)
                        }
                    }
                    cpb.start()
                } catch (e: Throwable) {
                    try { astralProc.destroyForcibly() } catch (_: Throwable) {}
                    companionProcess = null
                    main.post {
                        CoreBus.line(run, "[-] astral: failed to start tunnel over Astral (${e.message})")
                        CoreBus.exit(run, 1)
                        stopEverything()
                    }
                    return@thread
                }
                main.post {
                    process = proc
                    watchCoreNetwork(astralProc)
                }
                var tunSignaled = false
                try {
                    proc.inputStream.bufferedReader().forEachLine { line ->
                        CoreBus.line(run, line)
                        if (!tunSignaled && line.contains("listening on 127.0.0.1:${req.socksPort}")) {
                            tunSignaled = true
                            main.post {
                                if (process === proc && !stopping) onTunnelUp(proc)
                            }
                        }
                    }
                } catch (_: Throwable) {}
                val code = try { proc.waitFor() } catch (_: Throwable) { null }
                try { companionProcess?.destroyForcibly() } catch (_: Throwable) {}
                companionProcess = null
                killOrphanedAstralChildren()
                main.post { onCoreExit(proc, code) }
                return@thread
            }

            // CHAIN / ONLY MODE
            var carrierProc: Process? = null
            if (mode == "chain" && carrierPort > 0 && carrierArgs.isNotEmpty()) {
                val coreBin = File(applicationInfo.nativeLibraryDir, "liboryvexcore_cli.so")
                if (!coreBin.exists()) {
                    main.post {
                        CoreBus.line(run, "[-] astral: carrier core binary missing")
                        CoreBus.exit(run, 1)
                        stopEverything()
                    }
                    return@thread
                }
                CoreBus.line(run, "[*] astral: starting outer carrier on 127.0.0.1:$carrierPort")
                val cCmd = mutableListOf(coreBin.absolutePath)
                cCmd.addAll(carrierArgs)
                carrierProc = try {
                    val cpb = ProcessBuilder(cCmd)
                        .directory(filesDir)
                        .redirectErrorStream(true)
                    cpb.environment().apply {
                        put("HOME", filesDir.absolutePath)
                        put("TMPDIR", cacheDir.absolutePath)
                        put("RUST_LOG_STYLE", "never")
                        put("NO_COLOR", "1")
                        File(filesDir, "network-config.json").takeIf { it.exists() }?.let {
                            put("ORYVEX_NETWORK_CONFIG", it.absolutePath)
                        }
                    }
                    cpb.start()
                } catch (e: Throwable) {
                    main.post {
                        CoreBus.line(run, "[-] astral: failed to start carrier (${e.message})")
                        CoreBus.exit(run, 1)
                        stopEverything()
                    }
                    return@thread
                }
                companionProcess = carrierProc
                val cp = carrierProc
                val carrierSignaled = java.util.concurrent.atomic.AtomicBoolean(false)
                val carrierExited = java.util.concurrent.atomic.AtomicBoolean(false)
                thread(name = "oryvex-astral-carrier-$run", isDaemon = true) {
                    try {
                        cp.inputStream.bufferedReader().forEachLine { line ->
                            if (line.contains("listening on 127.0.0.1:$carrierPort")) {
                                carrierSignaled.set(true)
                            }
                            val trimmed = line.trimStart()
                            CoreBus.line(run, if (trimmed.startsWith("[=] up ")) trimmed else "[carrier] $line")
                        }
                    } catch (_: Throwable) {}
                    carrierExited.set(true)
                    if (!stopping && companionProcess === cp) {
                        CoreBus.line(run, "[-] astral: outer carrier exited unexpectedly")
                        main.post {
                            val active = process
                            if (active != null && !stopping && companionProcess === cp) {
                                try { active.destroyForcibly() } catch (_: Throwable) {}
                            }
                        }
                    }
                }
                val deadline = System.currentTimeMillis() + 90_000L
                var carrierReady = false
                while (System.currentTimeMillis() < deadline && !stopping && !carrierExited.get()) {
                    if (carrierSignaled.get()) {
                        try {
                            java.net.Socket().use { s ->
                                s.connect(InetSocketAddress("127.0.0.1", carrierPort), 400)
                            }
                            carrierReady = true
                            break
                        } catch (_: Throwable) {}
                    }
                    try { Thread.sleep(350L) } catch (_: Throwable) {}
                }
                if (!carrierReady || stopping) {
                    try { carrierProc.destroyForcibly() } catch (_: Throwable) {}
                    companionProcess = null
                    if (!stopping) {
                        main.post {
                            CoreBus.line(run, "[-] astral: outer carrier did not become ready")
                            CoreBus.exit(run, 1)
                            stopEverything()
                        }
                    }
                    return@thread
                }
            }

            if (stopping) return@thread
            val upstreamArg = if (mode == "chain" && carrierPort > 0) "127.0.0.1:$carrierPort" else null
            val aCmd = buildAstralCmd(req.socksPort, upstreamArg)
            CoreBus.line(run, "[*] astral: starting Astral Core (${country.ifEmpty { "Auto" }})")
            val proc = try {
                val apb = ProcessBuilder(aCmd)
                    .directory(astralRunStore)
                    .redirectErrorStream(true)
                apb.environment().apply {
                    put("HOME", astralRunStore.absolutePath)
                    put("TMPDIR", cacheDir.absolutePath)
                    if (psiphonBin.exists()) put("ASTRAL_PSIPHON_BIN", psiphonBin.absolutePath)
                }
                apb.start()
            } catch (e: Throwable) {
                try { carrierProc?.destroyForcibly() } catch (_: Throwable) {}
                companionProcess = null
                main.post {
                    CoreBus.line(run, "[-] astral: failed to launch (${e.message})")
                    CoreBus.exit(run, 1)
                    stopEverything()
                }
                return@thread
            }
            main.post {
                process = proc
                watchCoreNetwork(carrierProc ?: proc)
            }
            var tunSignaled = false
            try {
                proc.inputStream.bufferedReader().forEachLine { line ->
                    val trimmed = line.trimStart()
                    if (trimmed.startsWith("{\"data\":") && trimmed.contains("\"noticeType\":")) {
                        return@forEachLine
                    }
                    // Suppress harmless Android sandbox notices from Astral/Psiphon startup
                    if ((trimmed.contains("DoFileMigration") && trimmed.contains("old path does not exist")) ||
                        (trimmed.contains("hasRoutableIPv6Interface") && trimmed.contains("netlinkrib: permission denied"))
                    ) {
                        return@forEachLine
                    }
                    CoreBus.line(run, line)
                    if (!tunSignaled && line.contains("astral core tunnel ready")) {
                        tunSignaled = true
                        startAstralUidStatsThread(run, proc, java.util.concurrent.atomic.AtomicLong(0L))
                        main.post {
                            if (process === proc && !stopping) {
                                onTunnelUp(proc)
                            }
                        }
                    }
                }
            } catch (_: Throwable) {}
            val code = try { proc.waitFor() } catch (_: Throwable) { null }
            try { companionProcess?.destroyForcibly() } catch (_: Throwable) {}
            companionProcess = null
            killOrphanedAstralChildren()
            main.post { onCoreExit(proc, code) }
        }
    }

    /** Launches bundled libxray.so (when present in jniLibs) and hooks it into the whole-device TUN. */
    private fun launchXray(req: StartRequest) {
        if (process != null || foxActive || dnsActive) {
            queued = req
            shutdown()
            return
        }
        stopping = false
        request = req
        CoreBus.begin(req.runId)
        syncTileState(false)
        val run = req.runId
        val bin = File(applicationInfo.nativeLibraryDir, "libxray.so")
        if (!bin.exists()) {
            CoreBus.line(run, "[-] xray: libxray.so is not bundled in this APK build")
            CoreBus.exit(run, 1)
            stopEverything()
            return
        }
        val nameIdx = req.args.indexOf("--xray-name")
        val serverName = if (nameIdx >= 0 && nameIdx + 1 < req.args.size) req.args[nameIdx + 1] else "Xray"
        val apiIdx = req.args.indexOf("--xray-api-port")
        val apiPort = if (apiIdx >= 0 && apiIdx + 1 < req.args.size) req.args[apiIdx + 1].toIntOrNull() else null
        val cleanArgs = req.args.filterIndexed { idx, arg ->
            idx != nameIdx && idx != nameIdx + 1 && idx != apiIdx && idx != apiIdx + 1 && arg != "--snispoof-xray"
        }
        if (req.protocol == "snispoof" && req.args.contains("--snispoof-xray")) {
            val spoofBin = File(applicationInfo.nativeLibraryDir, "liboryvex_snispoof.so")
            val spoofCfg = File(filesDir, "snispoof/config.json")
            if (spoofBin.exists() && spoofCfg.exists()) {
                try {
                    val spb = ProcessBuilder(listOf(spoofBin.absolutePath, spoofCfg.absolutePath))
                        .directory(filesDir)
                        .redirectErrorStream(true)
                    spb.environment().apply {
                        put("HOME", filesDir.absolutePath)
                        put("TMPDIR", cacheDir.absolutePath)
                        put("RUST_LOG", "info")
                        put("NO_COLOR", "1")
                    }
                    val sp = spb.start()
                    companionProcess = sp
                    CoreBus.line(run, "[snispoof] started chained liboryvex_snispoof.so for Xray")
                    Thread({
                        try {
                            BufferedReader(InputStreamReader(sp.inputStream)).use { br ->
                                var ln: String? = br.readLine()
                                while (ln != null) {
                                    CoreBus.line(run, "[snispoof] $ln")
                                    ln = br.readLine()
                                }
                            }
                        } catch (_: Throwable) {
                        }
                    }, "snispoof-log").apply { isDaemon = true }.start()
                } catch (e: Throwable) {
                    CoreBus.line(run, "[snispoof] native core warning: ${e.message}")
                }
            }
        }
        CoreBus.line(run, "[*] xray: starting $serverName")
        val cmd = mutableListOf(bin.absolutePath)
        cmd.addAll(cleanArgs)
        val proc = try {
            val xpb = ProcessBuilder(cmd)
                .directory(filesDir)
                .redirectErrorStream(true)
            xpb.environment().apply {
                put("HOME", filesDir.absolutePath)
                put("TMPDIR", cacheDir.absolutePath)
                put("XRAY_LOCATION_ASSET", filesDir.absolutePath)
            }
            xpb.start()
        } catch (e: Throwable) {
            CoreBus.line(run, "[-] xray: failed to launch (${e.message})")
            CoreBus.exit(run, 1)
            stopEverything()
            return
        }
        process = proc
        updateNotification("Xray · $serverName")
        val xrayExited = java.util.concurrent.atomic.AtomicBoolean(false)
        thread(name = "oryvex-xray-$run", isDaemon = true) {
            try {
                proc.inputStream.bufferedReader().forEachLine { line ->
                    CoreBus.line(run, line)
                }
            } catch (_: Throwable) {}
            xrayExited.set(true)
            val code = try { proc.waitFor() } catch (_: Throwable) { null }
            main.post { onCoreExit(proc, code) }
        }
        thread(name = "oryvex-xray-probe-$run", isDaemon = true) {
            val deadline = System.currentTimeMillis() + 15_000L
            var ready = false
            while (System.currentTimeMillis() < deadline && !stopping && !xrayExited.get()) {
                try {
                    java.net.Socket().use { s ->
                        s.connect(InetSocketAddress("127.0.0.1", req.socksPort), 350)
                    }
                    ready = true
                    break
                } catch (_: Throwable) {
                    try { Thread.sleep(200L) } catch (_: Throwable) {}
                }
            }
            if (ready && !stopping && !xrayExited.get()) {
                main.post {
                    if (process === proc && !stopping) {
                        CoreBus.line(run, "[+] socks5 server listening on 127.0.0.1:${req.socksPort}")
                        CoreBus.line(run, "[+] xray is ready · $serverName")
                        onTunnelUp(proc)
                        if (apiPort != null && apiPort > 0) {
                            startXrayStatsThread(run, proc, bin, apiPort)
                        }
                    }
                }
            } else if (!stopping && !xrayExited.get()) {
                main.post {
                    if (process === proc && !stopping) {
                        CoreBus.line(run, "[-] xray: port 127.0.0.1:${req.socksPort} did not open in time")
                        try { proc.destroyForcibly() } catch (_: Throwable) {}
                    }
                }
            }
        }
    }

    /** Zero-latency DNS-only TUN (ported from Blackdey GameDnsVpnService): routes only /32 virtual DNS. */
    private fun launchDns(req: StartRequest) {
        if (dnsActive || foxActive || process != null) {
            queued = req
            shutdown()
            return
        }
        stopping = false
        request = req
        dnsActive = true
        CoreBus.begin(req.runId)
        syncTileState(false)
        val run = req.runId
        val pIdx = req.args.indexOf("--dns-primary")
        val sIdx = req.args.indexOf("--dns-secondary")
        val primary = if (pIdx >= 0 && pIdx + 1 < req.args.size) req.args[pIdx + 1].trim() else "10.202.10.10"
        val secondary = if (sIdx >= 0 && sIdx + 1 < req.args.size) req.args[sIdx + 1].trim() else ""
        val upstreams = mutableListOf<InetSocketAddress>()
        try {
            upstreams.add(InetSocketAddress(InetAddress.getByName(primary), 53))
            if (secondary.isNotEmpty()) upstreams.add(InetSocketAddress(InetAddress.getByName(secondary), 53))
        } catch (e: Throwable) {
            CoreBus.line(run, "[-] dns: invalid upstream address ($e)")
            shutdownDns()
            return
        }
        val pairLabel = if (secondary.isNotEmpty()) "$primary, $secondary" else primary
        CoreBus.line(run, "[*] dns: applying $pairLabel")
        updateNotification("DNS · $primary")

        try {
            val builder = Builder()
                .setSession("OryvexVPN DNS")
                .setMtu(1500)
                .addAddress("10.254.0.1", 32)
                .addDnsServer("10.254.0.2")
                .addRoute("10.254.0.2", 32)
                .setBlocking(true)
            try { builder.addDisallowedApplication(packageName) } catch (_: Throwable) {}
            val fd = builder.establish() ?: throw IllegalStateException("VPN permission missing")
            tun = fd
            val pool = Executors.newFixedThreadPool(4)
            dnsPool = pool
            dnsWorker = thread(name = "oryvex-dns-$run", isDaemon = true) {
                val input = FileInputStream(fd.fileDescriptor)
                val output = FileOutputStream(fd.fileDescriptor)
                val buf = ByteArray(32 * 1024)
                while (!Thread.currentThread().isInterrupted && tun === fd && dnsActive) {
                    val n = try { input.read(buf) } catch (_: Throwable) { break }
                    if (n <= 0) continue
                    val q = parseDnsUdpPacket(buf, n) ?: continue
                    pool.execute {
                        val answer = forwardDnsUdp(q.payload, upstreams) ?: return@execute
                        val pkt = buildDnsUdpResponse(q, answer.first, answer.second)
                        try { synchronized(output) { output.write(pkt) } } catch (_: Throwable) {}
                    }
                }
            }
            CoreBus.vpn(run, true)
            CoreBus.line(run, "[+] dns is ready · $pairLabel")
            syncTileState(true)
        } catch (e: Throwable) {
            CoreBus.line(run, "[-] dns: failed to start DNS-only VPN (${e.message})")
            CoreBus.vpn(run, false, e.message)
            shutdownDns()
        }
    }

    private fun shutdownDns() {
        if (!dnsActive || stopping) return
        stopping = true
        CoreBus.stopping = true
        syncTileState(false)
        val run = request?.runId ?: CoreBus.runId
        dnsActive = false
        dnsWorker?.interrupt()
        dnsWorker = null
        try { dnsPool?.shutdownNow() } catch (_: Throwable) {}
        dnsPool = null
        closeTun(run)
        stopping = false
        CoreBus.line(run, "[gui] DNS stopped")
        CoreBus.exit(run, 0)
        syncTileState(false)
        val next = queued
        queued = null
        if (next != null) launch(next) else stopEverything()
    }

    private data class DnsUdpQuery(
        val srcIp: ByteArray,
        val dstIp: ByteArray,
        val srcPort: Int,
        val dstPort: Int,
        val payload: ByteArray,
    )

    private fun parseDnsUdpPacket(packet: ByteArray, len: Int): DnsUdpQuery? {
        if (len < 28) return null
        val version = (packet[0].toInt() ushr 4) and 0xF
        if (version != 4) return null
        val ihl = (packet[0].toInt() and 0xF) * 4
        if (ihl < 20 || len < ihl + 8) return null
        if ((packet[9].toInt() and 0xFF) != 17) return null
        val flagsFrag = ((packet[6].toInt() and 0xFF) shl 8) or (packet[7].toInt() and 0xFF)
        if ((flagsFrag and 0x3FFF) != 0) return null
        val total = ((packet[2].toInt() and 0xFF) shl 8) or (packet[3].toInt() and 0xFF)
        val end = minOf(total, len)
        val srcPort = ((packet[ihl].toInt() and 0xFF) shl 8) or (packet[ihl + 1].toInt() and 0xFF)
        val dstPort = ((packet[ihl + 2].toInt() and 0xFF) shl 8) or (packet[ihl + 3].toInt() and 0xFF)
        if (dstPort != 53) return null
        val udpLen = ((packet[ihl + 4].toInt() and 0xFF) shl 8) or (packet[ihl + 5].toInt() and 0xFF)
        val payloadEnd = minOf(end, ihl + udpLen)
        if (payloadEnd <= ihl + 8) return null
        return DnsUdpQuery(
            srcIp = packet.copyOfRange(12, 16),
            dstIp = packet.copyOfRange(16, 20),
            srcPort = srcPort,
            dstPort = dstPort,
            payload = packet.copyOfRange(ihl + 8, payloadEnd),
        )
    }

    private fun buildDnsUdpResponse(q: DnsUdpQuery, answer: ByteArray, answerLen: Int): ByteArray {
        val udpLen = 8 + answerLen
        val total = 20 + udpLen
        val p = ByteArray(total)
        p[0] = 0x45
        p[2] = (total ushr 8).toByte(); p[3] = total.toByte()
        p[6] = 0x40
        p[8] = 64; p[9] = 17
        System.arraycopy(q.dstIp, 0, p, 12, 4)
        System.arraycopy(q.srcIp, 0, p, 16, 4)
        var sum = 0L
        var i = 0
        while (i < 20) {
            sum += ((p[i].toInt() and 0xFF) shl 8) or (p[i + 1].toInt() and 0xFF)
            i += 2
        }
        while ((sum shr 16) != 0L) sum = (sum and 0xFFFF) + (sum shr 16)
        val csum = (sum.inv() and 0xFFFF).toInt()
        p[10] = (csum ushr 8).toByte(); p[11] = csum.toByte()
        p[20] = (q.dstPort ushr 8).toByte(); p[21] = q.dstPort.toByte()
        p[22] = (q.srcPort ushr 8).toByte(); p[23] = q.srcPort.toByte()
        p[24] = (udpLen ushr 8).toByte(); p[25] = udpLen.toByte()
        System.arraycopy(answer, 0, p, 28, answerLen)
        return p
    }

    private fun forwardDnsUdp(payload: ByteArray, upstreams: List<InetSocketAddress>): Pair<ByteArray, Int>? {
        for (u in upstreams) {
            try {
                DatagramSocket().use { s ->
                    protect(s)
                    s.soTimeout = 2000
                    s.send(DatagramPacket(payload, payload.size, u))
                    val b = ByteArray(4096)
                    val p = DatagramPacket(b, b.size)
                    s.receive(p)
                    return b to p.length
                }
            } catch (_: Throwable) {}
        }
        return null
    }

    private fun shutdownFox() {
        if (!foxActive || stopping) return
        stopping = true
        CoreBus.stopping = true
        syncTileState(false)
        val run = request?.runId ?: CoreBus.runId
        updateNotification("Stopping Fox")
        foxMonitor?.let(main::removeCallbacks)
        foxMonitor = null
        stopFoxNetwork()
        closeTun(run)
        stopFoxCore()
        foxActive = false
        foxReady = false
        foxChecking = false
        foxLastGateway = ""
        foxLastCountry = ""
        stopping = false
        CoreBus.line(run, "[gui] Fox stopped")
        CoreBus.exit(run, 0)
        syncTileState(false)
        val next = queued
        queued = null
        if (next != null) launch(next) else stopEverything()
    }

    private fun killOrphanedAstralChildren() {
        try {
            val myUid = android.os.Process.myUid()
            val myPid = android.os.Process.myPid()
            val procDir = File("/proc")
            val pids = mutableListOf<Int>()
            procDir.listFiles()?.forEach { entry ->
                val pid = entry.name.toIntOrNull() ?: return@forEach
                if (pid == myPid) return@forEach
                try {
                    val status = File(entry, "status").readText()
                    val uidLine = status.lineSequence().firstOrNull { it.startsWith("Uid:") } ?: return@forEach
                    val procUid = uidLine.removePrefix("Uid:").trim().split(Regex("\\s+")).firstOrNull()?.toIntOrNull()
                    if (procUid != myUid) return@forEach
                    val cmdline = File(entry, "cmdline").readBytes().toString(Charsets.UTF_8)
                    if (cmdline.contains("libpsiphon_tunnel_core.so") ||
                        cmdline.contains("libastral_tunnel_core.so") ||
                        cmdline.contains("liboryvex_aether.so") ||
                        cmdline.contains("liboryvex_astral.so") ||
                        cmdline.contains("liboryvex_snispoof.so") ||
                        cmdline.contains("libaether.so")
                    ) {
                        pids.add(pid)
                    }
                } catch (_: Throwable) {}
            }
            if (pids.isNotEmpty()) {
                for (pid in pids) {
                    runCatching { android.os.Process.sendSignal(pid, 15) }
                }
                runCatching { Thread.sleep(120) }
                for (pid in pids) {
                    runCatching { android.os.Process.sendSignal(pid, 9) }
                }
            }
        } catch (_: Throwable) {}
    }

    private fun syncAetherCache(fromDir: File, toDir: File) {
        try {
            fromDir.listFiles()?.forEach { f ->
                if (f.isFile && (
                        (f.name.startsWith("aether-") && f.name.endsWith(".toml")) ||
                        f.name.startsWith("gateway-cache")
                    )
                ) {
                    runCatching { f.copyTo(File(toDir, f.name), overwrite = true) }
                }
            }
        } catch (_: Throwable) {}
    }

    private fun forceKill(proc: Process) {
        try {
            if (Build.VERSION.SDK_INT >= 26) {
                proc.destroyForcibly()
                return
            }
            val f = proc.javaClass.getDeclaredField("pid")
            f.isAccessible = true
            android.os.Process.sendSignal(f.getInt(proc), 9)
        } catch (_: Throwable) {
            try { proc.destroy() } catch (_: Throwable) {}
        }
    }

    private fun onCoreExit(proc: Process, code: Int?) {
        if (proc !== process) return
        val run = request?.runId ?: CoreBus.runId
        process = null
        cancelTimers()
        killOrphanedAstralChildren()
        closeTun(run)
        val wasStopping = stopping
        stopping = false
        CoreBus.line(run, if (wasStopping) "[gui] core stopped" else "[gui] core exited${code?.let { " with code $it" } ?: ""}")
        CoreBus.exit(run, code)
        syncTileState(false)
        val next = queued
        queued = null
        if (next != null) launch(next) else stopEverything()
    }

    private fun schedule(delay: Long, block: () -> Unit) {
        val r = Runnable { block() }
        timers.add(r)
        main.postDelayed(r, delay)
    }

    private fun cancelTimers() {
        for (r in timers) main.removeCallbacks(r)
        timers.clear()
    }

    private fun stopEverything() {
        syncTileState(false)
        try {
            if (Build.VERSION.SDK_INT >= 24) {
                stopForeground(Service.STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {}
        stopSelf()
    }

    override fun onRevoke() {
        CoreBus.line(CoreBus.runId, "[gui] the system revoked the VPN (did another VPN take over?)")
        queued = null
        shutdown()
    }

    override fun onDestroy() {
        cancelTimers()
        val run = request?.runId ?: CoreBus.runId
        foxMonitor?.let(main::removeCallbacks)
        foxMonitor = null
        stopFoxNetwork()
        closeTun(run)
        if (foxActive) {
            stopFoxCore()
            foxActive = false
            CoreBus.exit(run, null)
        }
        val proc = process
        process = null
        if (proc != null) {
            try { proc.destroy() } catch (_: Throwable) {}
            CoreBus.exit(run, null)
        }
        killOrphanedAstralChildren()
        syncTileState(false)
        super.onDestroy()
    }

    // --- notification -----------------------------------------------------------------------

    private fun immutable(): Int = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0

    private fun openAppIntent(): PendingIntent {
        val i = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(this, 0, i, immutable() or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    @Suppress("DEPRECATION")
    private fun buildNotification(text: String): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL_ID) == null) {
            val ch = NotificationChannel(CHANNEL_ID, getString(R.string.channel_name), NotificationManager.IMPORTANCE_LOW)
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
        val stopIntent = PendingIntent.getService(
            this, 1,
            Intent(this, OryvexVpnService::class.java).setAction(ACTION_STOP),
            immutable() or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL_ID) else Notification.Builder(this)
        b.setSmallIcon(R.drawable.ic_stat_core)
            .setContentTitle("OryvexVPN")
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setContentIntent(openAppIntent())
            .addAction(Notification.Action.Builder(0, getString(R.string.action_disconnect), stopIntent).build())
        b.setColor(0xFF0A84FF.toInt())
        return b.build()
    }

    private fun goForeground(text: String) {
        try {
            val n = buildNotification(text)
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(NOTIFICATION_ID, n)
            }
        } catch (_: Throwable) {}
    }

    private fun updateNotification(text: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(NOTIFICATION_ID, buildNotification(text))
        } catch (_: Throwable) {}
    }

    private fun ensureTowixSeedCache(): File? {
        return try {
            val entries = assets.list("towix-cache") ?: return null
            if (entries.isEmpty()) return null
            val outDir = File(filesDir, "towix-seed-cache")
            if (!outDir.exists()) outDir.mkdirs()
            val marker = File(outDir, ".seeded")
            if (!marker.exists()) {
                for (name in entries) {
                    if (name.endsWith(".lock") || name == "lock") continue
                    val dst = File(outDir, name)
                    assets.open("towix-cache/$name").use { input ->
                        dst.outputStream().use { output -> input.copyTo(output) }
                    }
                }
                marker.writeText("ok")
            }
            outDir
        } catch (_: Throwable) {
            null
        }
    }

    private fun startXrayStatsThread(run: Long, proc: Process, bin: File, apiPort: Int) {
        thread(name = "oryvex-xray-stats-$run", isDaemon = true) {
            val startedMs = System.currentTimeMillis()
            var lastUp = 0L
            var lastDown = 0L
            var lastTick = startedMs
            val entryRe = Regex("""\x22name\x22\s*:\s*\x22(outbound>>>[^\x22]+)\x22[\s\S]*?\x22value\x22\s*:\s*\x22?(\d+)\x22?""")
            while (process === proc && !stopping) {
                try {
                    Thread.sleep(2000L)
                } catch (_: InterruptedException) {
                    break
                }
                if (process !== proc || stopping) break
                try {
                    val q = ProcessBuilder(bin.absolutePath, "api", "statsquery", "-s", "127.0.0.1:$apiPort")
                        .redirectErrorStream(true)
                        .start()
                    val out = q.inputStream.bufferedReader().readText()
                    q.waitFor()
                    if (out.isBlank()) continue
                    var up = 0L
                    var down = 0L
                    for (m in entryRe.findAll(out)) {
                        val name = m.groupValues[1]
                        val v = m.groupValues[2].toLongOrNull() ?: 0L
                        if (name.endsWith(">>>uplink")) up += v
                        if (name.endsWith(">>>downlink")) down += v
                    }
                    val now = System.currentTimeMillis()
                    val dtMs = (now - lastTick).coerceAtLeast(1L)
                    val upRate = if (up >= lastUp) ((up - lastUp) * 1000L / dtMs) else 0L
                    val downRate = if (down >= lastDown) ((down - lastDown) * 1000L / dtMs) else 0L
                    lastUp = up
                    lastDown = down
                    lastTick = now
                    val secTotal = ((now - startedMs) / 1000L).coerceAtLeast(0L)
                    val h = (secTotal / 3600L).toString().padStart(2, '0')
                    val m = ((secTotal % 3600L) / 60L).toString().padStart(2, '0')
                    val s = (secTotal % 60L).toString().padStart(2, '0')
                    CoreBus.line(run, "[=] up ${formatBytesKt(up)} down ${formatBytesKt(down)} uptime $h:$m:$s bytes $up $down rate $upRate $downRate")
                } catch (_: Throwable) {}
            }
        }
    }

    private fun startAstralUidStatsThread(
        run: Long,
        proc: Process,
        lastCoreStatsMs: java.util.concurrent.atomic.AtomicLong,
    ) {
        thread(name = "oryvex-astral-stats-$run", isDaemon = true) {
            val uid = android.os.Process.myUid()
            val baseRx = android.net.TrafficStats.getUidRxBytes(uid).coerceAtLeast(0L)
            val baseTx = android.net.TrafficStats.getUidTxBytes(uid).coerceAtLeast(0L)
            val startedMs = System.currentTimeMillis()
            var lastUp = 0L
            var lastDown = 0L
            var lastTick = startedMs
            while (process === proc && !stopping && proc.isAlive) {
                try {
                    Thread.sleep(2000L)
                } catch (_: InterruptedException) {
                    break
                }
                if (process !== proc || stopping || !proc.isAlive) break
                val now = System.currentTimeMillis()
                // Yield to core-native [=] stats whenever the core is already reporting them.
                if (now - lastCoreStatsMs.get() < 4500L) continue
                val rawRx = android.net.TrafficStats.getUidRxBytes(uid)
                val rawTx = android.net.TrafficStats.getUidTxBytes(uid)
                if (rawRx < 0L || rawTx < 0L) continue
                val down = (rawRx - baseRx).coerceAtLeast(0L)
                val up = (rawTx - baseTx).coerceAtLeast(0L)
                val dtMs = (now - lastTick).coerceAtLeast(1L)
                val upRate = if (up >= lastUp) ((up - lastUp) * 1000L / dtMs) else 0L
                val downRate = if (down >= lastDown) ((down - lastDown) * 1000L / dtMs) else 0L
                lastUp = up
                lastDown = down
                lastTick = now
                val secTotal = ((now - startedMs) / 1000L).coerceAtLeast(0L)
                val h = (secTotal / 3600L).toString().padStart(2, '0')
                val m = ((secTotal % 3600L) / 60L).toString().padStart(2, '0')
                val s = (secTotal % 60L).toString().padStart(2, '0')
                CoreBus.line(
                    run,
                    "[=] up ${formatBytesKt(up)} down ${formatBytesKt(down)} uptime $h:$m:$s bytes $up $down rate $upRate $downRate",
                )
            }
        }
    }

    private fun formatBytesKt(bytes: Long): String {
        val units = arrayOf("B", "KiB", "MiB", "GiB", "TiB")
        var v = bytes.coerceAtLeast(0L).toDouble()
        var u = 0
        while (v >= 1024.0 && u < units.lastIndex) {
            v /= 1024.0
            u++
        }
        return if (u == 0) "${v.toLong()} B" else String.format(java.util.Locale.US, "%.1f %s", v, units[u])
    }
}
