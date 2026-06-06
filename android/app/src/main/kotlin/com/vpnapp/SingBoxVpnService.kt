package com.vpnapp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.net.TrafficStats
import android.net.VpnService
import android.os.Binder
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.util.Log
import com.hiddify.core.libbox.CommandServer
import com.hiddify.core.libbox.CommandServerHandler
import com.hiddify.core.libbox.ConnectionOwner
import com.hiddify.core.libbox.InterfaceUpdateListener
import com.hiddify.core.libbox.Libbox
import com.hiddify.core.libbox.LocalDNSTransport
import com.hiddify.core.libbox.NetworkInterfaceIterator
import com.hiddify.core.libbox.OverrideOptions
import com.hiddify.core.libbox.PlatformInterface
import com.hiddify.core.libbox.SetupOptions
import com.hiddify.core.libbox.StringIterator
import com.hiddify.core.libbox.SystemProxyStatus
import com.hiddify.core.libbox.TunOptions
import com.hiddify.core.libbox.WIFIState
import kotlinx.coroutines.*

/**
 * Android VpnService that manages the Hiddify-Core (sing-box) tunnel.
 *
 * Architecture:
 *   1. [startVpnTunnel] calls [Libbox.setup] then [Libbox.newCommandServer].
 *   2. [CommandServer.startOrReloadService] starts the core.
 *   3. The core calls our [openTun] callback to obtain the TUN file descriptor.
 *   4. We create the VPN interface via [VpnService.Builder] and return the fd.
 *   5. Every outgoing socket fd is passed to [autoDetectInterfaceControl]
 *      where we call [protect] to bypass the tunnel.
 *
 * ── Logcat filter ──────────────────────────────────────────────────────────
 *   adb logcat -s VLESS_VPN_SERVICE:V VLESS_VPN_PLUGIN:V flutter:V Libbox:V
 * ──────────────────────────────────────────────────────────────────────────
 */
class SingBoxVpnService : VpnService(), PlatformInterface, CommandServerHandler {

    companion object {
        const val TAG = "VLESS_VPN_SERVICE"
        const val ACTION_START          = "com.vpnapp.START_VPN"
        const val ACTION_STOP           = "com.vpnapp.STOP_VPN"
        const val ACTION_DISCONNECT     = "com.vpnapp.DISCONNECT_VPN"
        const val ACTION_TOGGLE         = "com.vpnapp.TOGGLE_VPN"
        const val ACTION_RELOAD         = "com.vpnapp.RELOAD_CONFIG"
        const val EXTRA_CONFIG          = "singbox_config"
        const val EXTRA_ALLOWED_APPS    = "allowed_apps"
        const val EXTRA_DISALLOWED_APPS = "disallowed_apps"
        const val EXTRA_SPLIT_MODE      = "split_mode"

        private const val NOTIFICATION_CHANNEL_ID = "vless_vpn_channel"
        private const val NOTIFICATION_ID         = 1001

        var statusCallback:  ((String) -> Unit)? = null
        var trafficCallback: ((Long, Long) -> Unit)? = null

        /** True while the sing-box tunnel is active (commandServer running). */
        @Volatile var isTunnelActive: Boolean = false
    }

    private val binder       = LocalBinder()
    private val serviceScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private var trafficJob:     Job?          = null
    private var commandServer:  CommandServer? = null

    /** Set/read from any thread — openTun() is called from a core goroutine. */
    @Volatile private var vpnInterface: ParcelFileDescriptor? = null

    // ── Saved state for toggle / reload ───────────────────────────────────
    @Volatile private var lastConfig:         String?        = null
    @Volatile private var lastAllowedApps:    Array<String>? = null
    @Volatile private var lastDisallowedApps: Array<String>? = null
    @Volatile private var lastSplitMode:      String         = "none"
    @Volatile private var lastOverrideOpts:   OverrideOptions? = null

    // ── Live traffic & ping state (updated each second) ──────────────────
    @Volatile private var prevRxBytes:      Long = 0L
    @Volatile private var prevTxBytes:      Long = 0L
    @Volatile private var lastUploadBps:    Long = 0L
    @Volatile private var lastDownloadBps:  Long = 0L

    inner class LocalBinder : Binder() {
        fun getService(): SingBoxVpnService = this@SingBoxVpnService
    }

    override fun onBind(intent: Intent?): IBinder = binder

    // ── Lifecycle ─────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        Log.i(TAG, "=== SingBoxVpnService onCreate ===")
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: "(null)"
        Log.i(TAG, "onStartCommand | action=$action | flags=$flags | startId=$startId")

        // Android requires startForeground() within 5 s of startForegroundService().
        promoteForeground()

        when (action) {
            ACTION_START -> {
                val config = intent?.getStringExtra(EXTRA_CONFIG)
                if (config == null) {
                    Log.e(TAG, "ACTION_START: EXTRA_CONFIG is missing — ignoring")
                    return START_NOT_STICKY
                }
                val allowedApps    = intent.getStringArrayExtra(EXTRA_ALLOWED_APPS)
                val disallowedApps = intent.getStringArrayExtra(EXTRA_DISALLOWED_APPS)
                val splitMode      = intent.getStringExtra(EXTRA_SPLIT_MODE) ?: "none"

                Log.i(TAG, "Config length   : ${config.length} chars")
                Log.i(TAG, "Config (first 800):\n${config.take(800)}")
                Log.i(TAG, "Split mode      : $splitMode")
                Log.i(TAG, "Allowed apps    : ${allowedApps?.toList() ?: "[]"}")
                Log.i(TAG, "Disallowed apps : ${disallowedApps?.toList() ?: "[]"}")

                startVpnTunnel(config, allowedApps, disallowedApps, splitMode)
            }
            ACTION_STOP -> {
                // Full shutdown — service terminates, notification disappears.
                Log.i(TAG, "ACTION_STOP received")
                stopVpnTunnel(stopService = true)
            }
            ACTION_DISCONNECT -> {
                // Soft disconnect from the Dart app — same path as the notification
                // "Отключить" button: tunnel stops, service + notification stay alive.
                Log.i(TAG, "ACTION_DISCONNECT received")
                if (commandServer != null) {
                    stopVpnTunnel(stopService = false)
                } else {
                    emitStatus("disconnected")
                }
            }
            ACTION_TOGGLE -> {
                // Toggle from the notification button — keep service alive so
                // the notification stays visible with the opposite action.
                Log.i(TAG, "ACTION_TOGGLE received — commandServer=${commandServer != null}")
                if (commandServer != null) {
                    stopVpnTunnel(stopService = false)
                } else {
                    val cfg = lastConfig
                    if (cfg != null) {
                        startVpnTunnel(cfg, lastAllowedApps, lastDisallowedApps, lastSplitMode)
                    } else {
                        Log.w(TAG, "ACTION_TOGGLE: no saved config — cannot restart")
                    }
                }
            }
            ACTION_RELOAD -> {
                val newConfig = intent?.getStringExtra(EXTRA_CONFIG)
                if (newConfig != null) {
                    Log.i(TAG, "ACTION_RELOAD: reloading config (${newConfig.length} chars)")
                    reloadVpnConfig(newConfig)
                } else {
                    Log.w(TAG, "ACTION_RELOAD: EXTRA_CONFIG missing — ignoring")
                }
            }
            else -> Log.w(TAG, "Unknown action: $action")
        }
        return START_STICKY
    }

    override fun onDestroy() {
        Log.i(TAG, "=== SingBoxVpnService onDestroy ===")
        cleanup()
        serviceScope.cancel()
        super.onDestroy()
    }

    override fun onRevoke() {
        Log.w(TAG, "VPN permission revoked by system")
        stopVpnTunnel()
        super.onRevoke()
    }

    // ── PlatformInterface ─────────────────────────────────────────────────

    /**
     * Called by the sing-box core when it needs a TUN file descriptor.
     * We build the VPN interface here and return the raw fd.
     */
    @Throws(Exception::class)
    override fun openTun(options: TunOptions): Int {
        Log.i(TAG, ">>> openTun() — sing-box is requesting a TUN fd")

        val builder = Builder().setSession(getString(R.string.vpn_session_name))

        // MTU
        val mtu = options.mtu.takeIf { it > 0 } ?: 9000
        builder.setMtu(mtu)
        Log.d(TAG, "  setMtu($mtu)")

        // IPv4 TUN addresses (e.g. 172.19.0.1/30 from the config)
        val addr4 = options.inet4Address
        while (addr4.hasNext()) {
            val p = addr4.next()
            builder.addAddress(p.address(), p.prefix())
            Log.d(TAG, "  addAddress: ${p.address()}/${p.prefix()}")
        }

        // IPv6 TUN addresses
        try {
            val addr6 = options.inet6Address
            while (addr6.hasNext()) {
                val p = addr6.next()
                builder.addAddress(p.address(), p.prefix())
                Log.d(TAG, "  addAddress IPv6: ${p.address()}/${p.prefix()}")
            }
        } catch (e: Exception) {
            Log.w(TAG, "  IPv6 addresses skipped: ${e.message}")
        }

        // Routes
        if (options.autoRoute) {
            // IPv4 default route — all IPv4 traffic goes through the TUN.
            builder.addRoute("0.0.0.0", 0)
            Log.d(TAG, "  addRoute: 0.0.0.0/0 (autoRoute IPv4)")

            // IPv6 default route — REQUIRED when inet6_address is set in the
            // TUN config.  Without this, Android never routes IPv6 traffic into
            // the tunnel and strict_route silently drops it, causing apps that
            // prefer IPv6 (AyuGram, WhatsApp, Telegram) to endlessly retry.
            try {
                builder.addRoute("::", 0)
                Log.d(TAG, "  addRoute: ::/0 (autoRoute IPv6)")
            } catch (e: Exception) {
                Log.w(TAG, "  addRoute ::/0 failed — IPv6 traffic won't be tunneled: ${e.message}")
            }
        } else {
            val r4 = options.inet4RouteAddress
            while (r4.hasNext()) {
                val p = r4.next()
                builder.addRoute(p.address(), p.prefix())
                Log.d(TAG, "  addRoute: ${p.address()}/${p.prefix()}")
            }
            // Explicit IPv6 routes when auto_route is off
            try {
                val r6 = options.inet6RouteAddress
                while (r6.hasNext()) {
                    val p = r6.next()
                    builder.addRoute(p.address(), p.prefix())
                    Log.d(TAG, "  addRoute IPv6: ${p.address()}/${p.prefix()}")
                }
            } catch (e: Exception) {
                Log.w(TAG, "  IPv6 explicit routes skipped: ${e.message}")
            }
        }

        // DNS server provided by the config
        try {
            val dnsAddr = options.dnsServerAddress.value
            if (dnsAddr.isNotBlank()) {
                builder.addDnsServer(dnsAddr)
                Log.d(TAG, "  addDnsServer: $dnsAddr")
            } else {
                builder.addDnsServer("1.1.1.1")
                Log.d(TAG, "  addDnsServer: 1.1.1.1 (fallback — core returned empty)")
            }
        } catch (e: Exception) {
            builder.addDnsServer("1.1.1.1")
            Log.w(TAG, "  addDnsServer: 1.1.1.1 (fallback — ${e.message})")
        }

        // Split tunneling: included packages (only these apps go through VPN)
        val incPkgs = options.includePackage
        while (incPkgs.hasNext()) {
            val pkg = incPkgs.next()
            try {
                builder.addAllowedApplication(pkg)
                Log.v(TAG, "  + allowedApp: $pkg")
            } catch (e: Exception) {
                Log.w(TAG, "  addAllowedApplication failed for $pkg: ${e.message}")
            }
        }

        // Split tunneling: excluded packages (these apps bypass the VPN)
        val excPkgs = options.excludePackage
        while (excPkgs.hasNext()) {
            val pkg = excPkgs.next()
            try {
                builder.addDisallowedApplication(pkg)
                Log.v(TAG, "  - disallowedApp: $pkg")
            } catch (e: Exception) {
                Log.w(TAG, "  addDisallowedApplication failed for $pkg: ${e.message}")
            }
        }

        // Always exclude our own package to prevent routing loops
        try {
            builder.addDisallowedApplication(packageName)
            Log.d(TAG, "  self-excluded: $packageName")
        } catch (e: Exception) {
            Log.w(TAG, "  Could not self-exclude: ${e.message}")
        }

        builder.setBlocking(false)

        Log.d(TAG, "Calling builder.establish()...")
        val pfd = builder.establish()
            ?: throw IllegalStateException(
                "VpnService.Builder.establish() returned null — " +
                "VPN permission may have been revoked or was never granted"
            )

        vpnInterface = pfd
        val fd = pfd.fd
        Log.i(TAG, "TUN interface established ✓  fd=$fd")
        return fd
    }

    /**
     * Called by the core for every outgoing socket before it connects.
     * We protect the fd so it bypasses the VPN tunnel (no routing loop).
     */
    override fun autoDetectInterfaceControl(fd: Int) {
        if (protect(fd)) {
            Log.v(TAG, "autoDetectInterfaceControl: protected fd=$fd ✓")
        } else {
            Log.w(TAG, "autoDetectInterfaceControl: protect() FAILED for fd=$fd")
        }
    }

    /** Tells the core to call [autoDetectInterfaceControl] for all sockets. */
    override fun usePlatformAutoDetectInterfaceControl(): Boolean = true

    override fun getInterfaces(): NetworkInterfaceIterator =
        object : NetworkInterfaceIterator {
            override fun hasNext(): Boolean = false
            override fun next(): com.hiddify.core.libbox.NetworkInterface? = null
        }

    override fun clearDNSCache() {
        Log.d(TAG, "clearDNSCache() called by core")
    }

    override fun sendNotification(notification: com.hiddify.core.libbox.Notification?) {
        notification?.let { Log.d(TAG, "Notification from core: ${it.title} — ${it.body}") }
    }

    override fun startDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {
        Log.d(TAG, "startDefaultInterfaceMonitor()")
    }

    override fun closeDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {
        Log.d(TAG, "closeDefaultInterfaceMonitor()")
    }

    /**
     * Called by the sing-box core for every new connection to determine which
     * Android app (UID / package) owns the socket.  The Go runtime immediately
     * dereferences the returned object, so we MUST NEVER return null here —
     * doing so causes the native crash:
     *   "nil pointer dereference in FindConnectionOwner"
     *
     * On API 29+ we delegate to [ConnectivityManager.getConnectionOwnerUid].
     * On older APIs (minSdk = 26) we return an empty [ConnectionOwner] so the
     * core can still route the packet even without owner information.
     */
    override fun findConnectionOwner(
        ipProtocol: Int,
        sourceAddress: String,
        sourcePort: Int,
        destinationAddress: String,
        destinationPort: Int,
    ): ConnectionOwner {
        val owner = ConnectionOwner()
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            try {
                val cm = getSystemService(CONNECTIVITY_SERVICE)
                        as android.net.ConnectivityManager
                val uid = cm.getConnectionOwnerUid(
                    ipProtocol,
                    java.net.InetSocketAddress(sourceAddress, sourcePort),
                    java.net.InetSocketAddress(destinationAddress, destinationPort),
                )
                owner.setUserId(uid)
                if (uid >= 0) {
                    val pkgName = packageManager.getNameForUid(uid) ?: ""
                    owner.setAndroidPackageName(pkgName)
                    Log.v(TAG, "findConnectionOwner: uid=$uid pkg=$pkgName")
                }
            } catch (e: Exception) {
                Log.w(TAG, "findConnectionOwner: lookup failed (${e.message}) — returning empty owner")
            }
        }
        return owner
    }

    override fun localDNSTransport(): LocalDNSTransport? = null

    override fun readWIFIState(): WIFIState? = null

    override fun includeAllNetworks(): Boolean = false

    override fun underNetworkExtension(): Boolean = false

    override fun useProcFS(): Boolean = false

    override fun systemCertificates(): StringIterator? = null

    // ── CommandServerHandler ──────────────────────────────────────────────

    override fun serviceReload() {
        Log.i(TAG, "CommandServerHandler.serviceReload() — core requested reload")
    }

    override fun serviceStop() {
        Log.i(TAG, "CommandServerHandler.serviceStop() — core requested stop")
        stopVpnTunnel(stopService = false)  // keep alive so notification stays visible
    }

    override fun setSystemProxyEnabled(enabled: Boolean) {
        Log.d(TAG, "setSystemProxyEnabled($enabled) — no-op on Android")
    }

    override fun getSystemProxyStatus(): SystemProxyStatus =
        SystemProxyStatus().apply { setAvailable(false); setEnabled(false) }

    override fun writeDebugMessage(message: String) {
        Log.d("Libbox", message)
    }

    // ── Tunnel start/stop ─────────────────────────────────────────────────

    private fun startVpnTunnel(
        config: String,
        allowedApps: Array<String>?,
        disallowedApps: Array<String>?,
        splitMode: String,
    ) {
        // Persist state for toggle (restart without UI) and reload.
        lastConfig         = config
        lastAllowedApps    = allowedApps
        lastDisallowedApps = disallowedApps
        lastSplitMode      = splitMode

        serviceScope.launch {
            Log.i(TAG, ">>> startVpnTunnel BEGIN")
            try {
                emitStatus("connecting")

                // 1. One-time library initialisation
                Log.d(TAG, "Libbox.setup()...")
                val setupOpts = SetupOptions().apply {
                    setBasePath(filesDir.absolutePath)
                    setWorkingPath(filesDir.absolutePath)
                    setTempPath(cacheDir.absolutePath)
                    setFixAndroidStack(true)
                }
                Libbox.setup(setupOpts)
                Log.i(TAG, "Libbox.setup() ✓  basePath=${filesDir.absolutePath}")

                // 2. Split-tunnel override (passed to the core; returned in openTun() TunOptions)
                val overrideOpts = OverrideOptions()
                when (splitMode) {
                    "include" -> {
                        val apps = allowedApps ?: emptyArray()
                        Log.d(TAG, "Split INCLUDE: ${apps.size} apps")
                        overrideOpts.setIncludePackage(ListStringIterator(apps.toList()))
                    }
                    "exclude" -> {
                        val apps = disallowedApps ?: emptyArray()
                        Log.d(TAG, "Split EXCLUDE: ${apps.size} apps")
                        overrideOpts.setExcludePackage(ListStringIterator(apps.toList()))
                    }
                    else -> Log.d(TAG, "Split tunnel: disabled")
                }
                lastOverrideOpts = overrideOpts

                // 3. Create CommandServer — this is the sing-box service manager.
                //    The core will call our openTun() from here when it needs a TUN.
                Log.d(TAG, "Creating CommandServer...")
                val server = Libbox.newCommandServer(
                    this@SingBoxVpnService,   // CommandServerHandler
                    this@SingBoxVpnService,   // PlatformInterface
                )
                commandServer = server
                Log.i(TAG, "CommandServer created ✓")

                // 4. Start sing-box — triggers openTun() callback synchronously before returning
                //    Inject a log output file into the config so the Go core's messages
                //    (VLESS dial errors, TLS failures, etc.) are written to a file we can read.
                val logFile = "${filesDir.absolutePath}/box.log"
                val configWithLog = injectLogOutput(config, logFile)
                Log.i(TAG, ">>> commandServer.startOrReloadService()...")
                server.startOrReloadService(configWithLog, overrideOpts)
                Log.i(TAG, ">>> startOrReloadService() returned ✓")

                // Give the core 4 seconds to attempt connections, then dump its log.
                serviceScope.launch {
                    delay(4000)
                    dumpCoreLog(logFile)
                }

                isTunnelActive = true
                emitStatus("connected")
                Log.i(TAG, "=== VPN CONNECTED ===")
                startTrafficMonitor()

            } catch (e: Exception) {
                Log.e(TAG, "!!! startVpnTunnel FAILED: ${e.javaClass.simpleName}: ${e.message}", e)
                isTunnelActive = false
                emitStatus("error:${e.message}")
                cleanup()
            }
        }
    }

    /**
     * Reloads the sing-box configuration without tearing down the TUN interface.
     * Called from [ACTION_RELOAD] (triggered by the Dart auto-update subscription logic).
     */
    private fun reloadVpnConfig(newConfig: String) {
        lastConfig = newConfig
        serviceScope.launch {
            try {
                val logFile = "${filesDir.absolutePath}/box.log"
                val configWithLog = injectLogOutput(newConfig, logFile)
                Log.i(TAG, ">>> reloadVpnConfig: calling startOrReloadService()")
                commandServer?.startOrReloadService(configWithLog, lastOverrideOpts ?: OverrideOptions())
                Log.i(TAG, ">>> reloadVpnConfig done ✓")
            } catch (e: Exception) {
                Log.e(TAG, "reloadVpnConfig failed: ${e.message}", e)
            }
        }
    }

    /**
     * Tears down the VPN tunnel.
     *
     * @param stopService if **true** the service also calls [stopSelf] and the
     *   foreground notification disappears (used for explicit "Stop" from the app).
     *   If **false** the service stays alive and the notification transitions to
     *   "disconnected" with a "Connect" button (used for the notification toggle).
     */
    private fun stopVpnTunnel(stopService: Boolean = true) {
        serviceScope.launch {
            Log.i(TAG, ">>> stopVpnTunnel BEGIN (stopService=$stopService)")
            emitStatus("disconnecting")
            try {
                Log.d(TAG, "commandServer.closeService()...")
                commandServer?.closeService()
                Log.d(TAG, "commandServer.close()...")
                commandServer?.close()
            } catch (e: Exception) {
                Log.e(TAG, "Error stopping CommandServer: ${e.message}", e)
            } finally {
                commandServer = null
                isTunnelActive = false
            }
            cleanup()
            emitStatus("disconnected")
            Log.i(TAG, "=== VPN DISCONNECTED ===")
            if (stopService) {
                stopSelf()
            }
            // else: service stays alive; emitStatus("disconnected") already updated
            // the notification to show "Connect" button via buildNotification().
        }
    }

    // ── Traffic monitor ───────────────────────────────────────────────────

    private fun startTrafficMonitor() {
        trafficJob?.cancel()
        // Snapshot initial counters so the first delta is meaningful.
        prevRxBytes = safeRxBytes()
        prevTxBytes = safeTxBytes()

        trafficJob = serviceScope.launch {
            var tick = 0
            while (isActive) {
                delay(1000)
                tick++

                val curRx = safeRxBytes()
                val curTx = safeTxBytes()
                lastDownloadBps = (curRx - prevRxBytes).coerceAtLeast(0)
                lastUploadBps   = (curTx - prevTxBytes).coerceAtLeast(0)
                prevRxBytes = curRx
                prevTxBytes = curTx

                trafficCallback?.invoke(lastUploadBps, lastDownloadBps)

                if (commandServer != null) {
                    updateNotification("connected")
                }

                if (tick % 30 == 0) {
                    Log.d(TAG, "Tick #$tick | ↑${formatSpeed(lastUploadBps)} ↓${formatSpeed(lastDownloadBps)}" +
                        " | fd=${vpnInterface?.fd ?: "null"}")
                }
            }
        }
        Log.d(TAG, "Traffic monitor started")
    }

    /** Returns total received bytes, or falls back to last known value on error. */
    private fun safeRxBytes(): Long {
        val v = TrafficStats.getTotalRxBytes()
        return if (v == TrafficStats.UNSUPPORTED.toLong() || v < 0) prevRxBytes else v
    }

    /** Returns total transmitted bytes, or falls back to last known value on error. */
    private fun safeTxBytes(): Long {
        val v = TrafficStats.getTotalTxBytes()
        return if (v == TrafficStats.UNSUPPORTED.toLong() || v < 0) prevTxBytes else v
    }

    // ── Foreground notification ───────────────────────────────────────────

    private fun createNotificationChannel() {
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            getString(R.string.notif_channel_name),
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = getString(R.string.notif_channel_desc)
            setShowBadge(false)
        }
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager)
            .createNotificationChannel(channel)
        Log.d(TAG, "Notification channel created: $NOTIFICATION_CHANNEL_ID")
    }

    private fun promoteForeground() {
        val notif = buildNotification("connecting")
        try {
            startForeground(NOTIFICATION_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            Log.i(TAG, "startForeground() ✓")
        } catch (e: Exception) {
            Log.e(TAG, "startForeground() failed: ${e.message}", e)
        }
    }

    // ── Helpers ───────────────────────────────────────────────────────────

    private fun emitStatus(status: String) {
        Log.i(TAG, "Status → $status")
        statusCallback?.invoke(status)
        updateNotification(status)
    }

    private fun updateNotification(status: String) {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIFICATION_ID, buildNotification(status))
    }

    /**
     * Builds a [Notification] for the given VPN [status].
     *
     * • **connected**    — upload/download speed, "Отключить" action button.
     * • **disconnected** — "Нажмите для подключения", "Подключить" action button.
     *                      Notification stays visible (setOngoing = true) so the
     *                      user can reconnect without opening the app.
     * • **connecting / disconnecting / error** — informational text, no action.
     */
    private fun buildNotification(status: String): Notification {
        val isConnected    = (status == "connected")
        val isDisconnected = (status == "disconnected")

        val contentText = when {
            isConnected                -> buildStatusLine()
            status == "connecting"     -> getString(R.string.notif_connecting)
            status == "disconnecting"  -> getString(R.string.notif_disconnecting)
            status.startsWith("error") -> getString(R.string.notif_error, status.removePrefix("error:"))
            isDisconnected             -> getString(R.string.notif_disconnected)
            else                       -> getString(R.string.notif_idle)
        }

        val openPi = packageManager
            .getLaunchIntentForPackage(packageName)
            ?.let { PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE) }

        val togglePi = PendingIntent.getService(
            this, 1,
            Intent(this, SingBoxVpnService::class.java).apply { action = ACTION_TOGGLE },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = Notification.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setContentTitle(getString(R.string.notif_title))
            .setContentText(contentText)
            .setSmallIcon(R.drawable.ic_notification)
            // Ongoing keeps notification visible and non-dismissible while connected
            // or while service is alive in standby (disconnected).
            .setOngoing(isConnected || isDisconnected)
            .apply { if (openPi != null) setContentIntent(openPi) }

        when {
            isConnected -> builder.addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel),
                    getString(R.string.notif_action_disconnect),
                    togglePi,
                ).build()
            )
            isDisconnected -> builder.addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, android.R.drawable.ic_menu_upload),
                    getString(R.string.notif_action_connect),
                    togglePi,
                ).build()
            )
        }

        return builder.build()
    }

    /** Formats the upload/download speed line shown in the notification body. */
    private fun buildStatusLine(): String {
        val up   = formatSpeed(lastUploadBps)
        val down = formatSpeed(lastDownloadBps)
        return "↑$up  ↓$down"
    }

    private fun formatSpeed(bps: Long): String = when {
        bps >= 1_048_576 -> "%.1f MB/s".format(bps / 1_048_576.0)
        bps >= 1_024     -> "%.0f KB/s".format(bps / 1_024.0)
        else             -> "${bps} B/s"
    }

    private fun cleanup() {
        Log.d(TAG, "cleanup() | vpnInterface=${vpnInterface?.fd ?: "null"}")
        trafficJob?.cancel()
        trafficJob = null
        val iface = vpnInterface
        vpnInterface = null
        if (iface != null) {
            try {
                iface.close()
                Log.d(TAG, "VPN interface closed ✓")
            } catch (e: Exception) {
                Log.e(TAG, "Error closing VPN interface: ${e.message}")
            }
        } else {
            Log.d(TAG, "cleanup(): vpnInterface was already null")
        }
    }

    // ── StringIterator adapter ────────────────────────────────────────────

    /** Wraps a Kotlin [List] as a [StringIterator] for Hiddify-Core APIs. */
    private class ListStringIterator(private val list: List<String>) : StringIterator {
        private var index = 0
        override fun hasNext(): Boolean = index < list.size
        override fun len():     Int     = list.size
        override fun next():    String  = list[index++]
    }

    // ── Debug helpers ─────────────────────────────────────────────────────

    /**
     * Injects `"output": logPath` and `"level": "debug"` into the log block of the
     * sing-box JSON config so the Go core writes its messages to a file.
     * The replacement is safe because we always generate a config that starts with
     * `{"log":{"level":"info",...}` or `{"log":{"level":"debug",...}`.
     */
    private fun injectLogOutput(config: String, logPath: String): String {
        // Replace the first occurrence of the log level declaration.
        // Config format: {"log":{"level":"info","timestamp":true},...}
        //                {"log":{"level":"debug","timestamp":true},...}
        // We insert  ,"output":"<path>"  right after the level value.
        val pattern = Regex(""""level"\s*:\s*"(info|debug|warn|error|trace)"""")
        val replaced = pattern.replaceFirst(config,
            """"level":"debug","output":"$logPath"""")
        return if (replaced == config) {
            Log.w(TAG, "injectLogOutput: pattern not found — config unchanged")
            config
        } else {
            Log.d(TAG, "injectLogOutput: log → $logPath")
            replaced
        }
    }

    /** Reads the core's log file and prints every line at INFO level. */
    private fun dumpCoreLog(logPath: String) {
        try {
            val file = java.io.File(logPath)
            if (!file.exists()) {
                Log.w(TAG, "=== Core log file NOT found: $logPath ===")
                return
            }
            val lines = file.readLines()
            Log.i(TAG, "=== Core log ($logPath, ${lines.size} lines) ===")
            lines.takeLast(200).forEach { line ->
                Log.i(TAG, "CORE | $line")
            }
            Log.i(TAG, "=== End of core log ===")
        } catch (e: Exception) {
            Log.e(TAG, "dumpCoreLog failed: ${e.message}")
        }
    }
}
