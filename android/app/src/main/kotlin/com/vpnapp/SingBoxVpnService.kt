package com.vpnapp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.TrafficStats
import android.net.VpnService
import android.os.Binder
import android.os.Build
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.os.PowerManager
import android.os.SystemClock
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
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.concurrent.atomic.AtomicBoolean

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
        const val EXTRA_SERVER_NAME     = "server_name"

        private const val NOTIFICATION_CHANNEL_ID = "vless_vpn_channel"
        private const val NOTIFICATION_ID         = 1001
        private const val STOP_TUNNEL_TIMEOUT_MS  = 4_000L
        private const val DISCONNECT_WATCHDOG_MS  = 10_000L

        private val stopVpnInProgress = AtomicBoolean(false)

        /** True while [stopVpnTunnel] is tearing down the tunnel. */
        fun isStopInProgress(): Boolean = stopVpnInProgress.get()

        var statusCallback:  ((String) -> Unit)? = null
        var trafficCallback: ((Long, Long) -> Unit)? = null

        /** True while the sing-box tunnel is active (commandServer running). */
        @Volatile var isTunnelActive: Boolean = false

        /** Running service instance for VkTurnProxy socket protect. */
        @Volatile var runningInstance: SingBoxVpnService? = null

        private const val IFACE_MONITOR_DEBOUNCE_MS = 500L
        /** Minimum gap between full sing-box reloads triggered by network flaps. */
        private const val IFACE_RELOAD_COOLDOWN_MS = 90_000L
        private const val DEFAULT_TUN_MTU = 1420

        // SharedPreferences keys for persisting VPN config across service restarts.
        private const val PREFS_NAME                = "vpn_service_prefs"
        private const val PREF_LAST_CONFIG          = "last_config"
        private const val PREF_LAST_SPLIT_MODE      = "last_split_mode"
        private const val PREF_LAST_ALLOWED_APPS    = "last_allowed_apps"
        private const val PREF_LAST_DISALLOWED_APPS = "last_disallowed_apps"
    

        fun reloadLastConfig() {
            runningInstance?.reloadLastVpnConfig()
        }

        /** Completes when [reloadVpnConfig] finishes (success or failure). */
        @Volatile var pendingReloadResult: CompletableDeferred<kotlin.Result<Unit>>? = null

        fun completePendingReload(success: Boolean, error: Throwable? = null) {
            val pending = pendingReloadResult ?: return
            if (success) {
                pending.complete(kotlin.Result.success(Unit))
            } else {
                pending.complete(kotlin.Result.failure(error ?: Exception("reload failed")))
            }
        }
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
    @Volatile private var lastNotificationStatus: String = "disconnected"
    private var disconnectWatchdog: Job? = null
    private var foregroundPromoted = false
    private var tunnelWakeLock: PowerManager.WakeLock? = null
    private val reloadMutex = Mutex()
    @Volatile private var lastReloadAtMs: Long = 0L

    inner class LocalBinder : Binder() {
        fun getService(): SingBoxVpnService = this@SingBoxVpnService
    }

    override fun onBind(intent: Intent?): IBinder = binder

    // ── Lifecycle ─────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        runningInstance = this
        Log.i(TAG, "=== SingBoxVpnService onCreate ===")
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            // Android killed the service under memory pressure and restarted it via START_STICKY.
            // The in-memory VPN state is gone — restore from SharedPreferences so the tunnel
            // reconnects automatically without any user interaction.
            Log.i(TAG, "onStartCommand: null intent (START_STICKY restart) — restoring VPN")
            restoreVpnFromPrefs()
            return START_STICKY
        }
        val action = intent.action ?: "(null)"
        Log.i(TAG, "onStartCommand | action=$action | flags=$flags | startId=$startId")

        when (action) {
            ACTION_START -> {
                val startIntent = intent ?: run {
                    Log.e(TAG, "ACTION_START: intent is null — ignoring")
                    return START_NOT_STICKY
                }
                // startForegroundService() requires promote within 5 s — only here use "connecting".
                promoteForeground("connecting")
                val config = startIntent.getStringExtra(EXTRA_CONFIG)
                if (config == null) {
                    Log.e(TAG, "ACTION_START: EXTRA_CONFIG is missing — ignoring")
                    return START_NOT_STICKY
                }
                val allowedApps    = startIntent.getStringArrayExtra(EXTRA_ALLOWED_APPS)
                val disallowedApps = startIntent.getStringArrayExtra(EXTRA_DISALLOWED_APPS)
                val splitMode      = startIntent.getStringExtra(EXTRA_SPLIT_MODE) ?: "none"
                currentServerName  = startIntent.getStringExtra(EXTRA_SERVER_NAME) ?: ""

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
                ensureForeground(resolveNotificationStatus())
                when {
                    commandServer != null -> stopVpnTunnel(stopService = false)
                    stopVpnInProgress.get() -> {
                        // Notification toggle already stopped the tunnel natively;
                        // do not overwrite "disconnected" with "disconnecting".
                        Log.i(TAG, "ACTION_DISCONNECT: stop already in progress — no-op")
                    }
                    else -> emitStatus("disconnected")
                }
            }
            ACTION_TOGGLE -> {
                // Toggle from the notification button — keep service alive so
                // the notification stays visible with the opposite action.
                ensureForeground(resolveNotificationStatus())
                Log.i(TAG, "ACTION_TOGGLE received — commandServer=${commandServer != null}")
                if (commandServer != null) {
                    Log.i(TAG, "ACTION_TOGGLE disconnect — native stop + Flutter VK cleanup")
                    stopVpnTunnel(stopService = false)
                    SingBoxPlugin.notifyDisconnectRequestedFromNotification()
                } else {
                    reconnectFromNotification()
                }
            }
            ACTION_RELOAD -> {
                ensureForeground(resolveNotificationStatus())
                intent?.getStringExtra(EXTRA_SERVER_NAME)?.takeIf { it.isNotBlank() }?.let {
                    currentServerName = it
                }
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
        runningInstance = null
        VkTurnProxyNative.resetVpnServiceReady()
        cleanup()
        serviceScope.cancel()
        ifaceScope.cancel()
        ifaceDebounceJob?.cancel()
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

        // MTU — never fall back to jumbo frames on mobile paths.
        val mtu = options.mtu.takeIf { it > 0 } ?: DEFAULT_TUN_MTU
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
        // Called for every outbound socket — avoid per-packet string allocation.
        if (!protect(fd)) {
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

    // ── Default-interface monitor (WiFi ↔ LTE) ───────────────────────────────
    @Volatile private var ifaceListener: InterfaceUpdateListener? = null
    @Volatile private var ifaceCallback: ConnectivityManager.NetworkCallback? = null
    @Volatile private var lastIfaceHandle: Long = 0L
    @Volatile private var lastIfaceTransport: String = ""
    private val ifaceScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    @Volatile private var ifaceDebounceJob: kotlinx.coroutines.Job? = null

    override fun startDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {
        Log.d(TAG, "startDefaultInterfaceMonitor()")
        ifaceListener = listener
        val cm = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) =
                dispatchIfaceChange(cm, network, "available")
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                cm.registerDefaultNetworkCallback(callback)
            } else {
                cm.registerNetworkCallback(
                    NetworkRequest.Builder()
                        .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                        .build(),
                    callback,
                )
            }
            ifaceCallback = callback
            Log.i(TAG, "startDefaultInterfaceMonitor: callback registered")
        } catch (e: Exception) {
            Log.e(TAG, "startDefaultInterfaceMonitor: register failed: ${e.message}")
        }
    }

    override fun closeDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {
        Log.d(TAG, "closeDefaultInterfaceMonitor()")
        ifaceListener = null
        val cm = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager
        val cb = ifaceCallback
        if (cm != null && cb != null) {
            try { cm.unregisterNetworkCallback(cb) } catch (e: Exception) {
                Log.w(TAG, "closeDefaultInterfaceMonitor: unregister failed: ${e.message}")
            }
        }
        ifaceCallback = null
        // Do NOT reset lastIfaceHandle here. After a reload, startDefaultInterfaceMonitor
        // fires onAvailable for the same network — if handle matches, it is ignored and
        // does not trigger another reload (prevents an infinite reload loop).
        // Keep lastIfaceTransport as well so the next flap still knows the previous transport.
        ifaceDebounceJob?.cancel()
    }

    private fun dispatchIfaceChange(cm: ConnectivityManager, network: Network, reason: String) {
        val handle = network.networkHandle
        if (handle == lastIfaceHandle) return

        ifaceDebounceJob?.cancel()
        ifaceDebounceJob = ifaceScope.launch {
            delay(IFACE_MONITOR_DEBOUNCE_MS)

            val lp = cm.getLinkProperties(network) ?: return@launch
            val ifaceName = lp.interfaceName ?: return@launch
            val caps = cm.getNetworkCapabilities(network) ?: return@launch

            // Skip the VPN's own TUN interface — routing outbound through it creates a loop.
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) {
                Log.i(TAG, "network change: VPN TUN ($ifaceName) — skip (routing loop prevention)")
                return@launch
            }

            val metered = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            val transport = networkTransportLabel(caps)
            val ifaceIndex = runCatching {
                java.net.NetworkInterface.getByName(ifaceName)?.index ?: 0
            }.getOrDefault(0)
            val prevHandle = lastIfaceHandle
            val prevTransport = lastIfaceTransport
            lastIfaceHandle = handle
            lastIfaceTransport = transport

            Log.i(
                TAG,
                "default interface changed ($reason): iface=$ifaceName idx=$ifaceIndex " +
                    "metered=$metered transport=$transport " +
                    "(prevTransport=$prevTransport handle $prevHandle→$handle)",
            )

            if (!isTunnelActive) return@launch

            if (!shouldReloadOnIfaceChange()) {
                Log.i(TAG, "network change: VK TURN — skip interface update and reload")
                return@launch
            }

            // Always tell the core about the new default interface.
            try {
                ifaceListener?.updateDefaultInterface(ifaceName, ifaceIndex, metered, false)
            } catch (e: Exception) {
                Log.w(TAG, "updateDefaultInterface failed: ${e.message}")
            }

            // Same physical transport (e.g. LTE tower handoff) — interface update is enough.
            // Full reload only when Wi‑Fi ↔ cellular (or similar) actually changes.
            val transportChanged = prevTransport.isNotEmpty() && prevTransport != transport
            if (!transportChanged) {
                Log.i(TAG, "network change: same transport ($transport) — skip full reload")
                return@launch
            }

            val now = SystemClock.elapsedRealtime()
            val sinceLast = now - lastReloadAtMs
            if (lastReloadAtMs > 0L && sinceLast < IFACE_RELOAD_COOLDOWN_MS) {
                Log.i(
                    TAG,
                    "network change: reload cooldown (${sinceLast}ms < ${IFACE_RELOAD_COOLDOWN_MS}ms) — skip",
                )
                return@launch
            }

            Log.i(TAG, "network change → reloading sing-box config to reconnect outbounds")
            reloadLastVpnConfig()
        }
    }

    private fun networkTransportLabel(caps: NetworkCapabilities): String = when {
        caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
        caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
        caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
        else -> "other"
    }

    /**
     * VK TURN uses bootstrap (no WG) then full WG config. Reloading sing-box on every
     * default-network flap during connect can revert to bootstrap and break traffic.
     * Full VK sessions are re-synced via [VkTurnNetworkWatcher] + native reloadVpn.
     */
    private fun shouldReloadOnIfaceChange(): Boolean {
        val config = lastConfig ?: return false
        val isVkBootstrap =
            config.contains("\"final\":\"direct\"") && !config.contains("wg-out-0")
        if (isVkBootstrap) return false
        val isVkTurnFull =
            config.contains("wg-out-0") &&
                (config.contains("127.0.0.1") || config.contains("\"server\":\"127.0.0.1\""))
        if (isVkTurnFull) return false
        return true
    }

    private fun acquireTunnelWakeLock() {
        if (tunnelWakeLock?.isHeld == true) return
        val pm = getSystemService(POWER_SERVICE) as? PowerManager ?: return
        tunnelWakeLock = pm.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "vless_vpn::tunnel",
        ).apply {
            setReferenceCounted(false)
            acquire()
        }
        Log.i(TAG, "tunnel PARTIAL_WAKE_LOCK acquired")
    }

    private fun releaseTunnelWakeLock() {
        tunnelWakeLock?.let {
            if (it.isHeld) {
                it.release()
                Log.i(TAG, "tunnel PARTIAL_WAKE_LOCK released")
            }
        }
        tunnelWakeLock = null
    }
    // ─────────────────────────────────────────────────────────────────────────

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

    // ── SharedPreferences persistence ─────────────────────────────────────

    private fun persistVpnConfig(
        config: String,
        allowedApps: Array<String>?,
        disallowedApps: Array<String>?,
        splitMode: String,
    ) {
        getSharedPreferences(PREFS_NAME, MODE_PRIVATE).edit().apply {
            putString(PREF_LAST_CONFIG, config)
            putString(PREF_LAST_SPLIT_MODE, splitMode)
            putStringSet(PREF_LAST_ALLOWED_APPS, allowedApps?.toSet())
            putStringSet(PREF_LAST_DISALLOWED_APPS, disallowedApps?.toSet())
        }.apply()
        Log.d(TAG, "VPN config persisted to SharedPreferences")
    }

    private fun clearPersistedVpnConfig() {
        getSharedPreferences(PREFS_NAME, MODE_PRIVATE).edit().clear().apply()
        Log.d(TAG, "Persisted VPN config cleared")
    }

    private fun restoreVpnFromPrefs() {
        val prefs = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
        val config = prefs.getString(PREF_LAST_CONFIG, null) ?: run {
            Log.i(TAG, "START_STICKY: no saved VPN config — service stays idle")
            return
        }
        val splitMode      = prefs.getString(PREF_LAST_SPLIT_MODE, "none") ?: "none"
        val allowedApps    = prefs.getStringSet(PREF_LAST_ALLOWED_APPS, null)?.toTypedArray()
        val disallowedApps = prefs.getStringSet(PREF_LAST_DISALLOWED_APPS, null)?.toTypedArray()
        Log.i(TAG, "START_STICKY: restoring VPN tunnel from persisted config")
        promoteForeground("connecting")
        startVpnTunnel(config, allowedApps, disallowedApps, splitMode)
    }

    /**
     * Notification "Connect" / Reconnect.
     *
     * Prefer a native restart from [lastConfig] for ordinary proxy sessions so the
     * button works even when Flutter has no EventChannel listener yet (app killed
     * from recents, cold start, etc.). VK TURN still needs the Dart connect flow.
     */
    private fun reconnectFromNotification() {
        val config = lastConfig
        if (config != null && !isVkTurnConfig(config)) {
            Log.i(TAG, "ACTION_TOGGLE connect — native reconnect from lastConfig")
            startVpnTunnel(config, lastAllowedApps, lastDisallowedApps, lastSplitMode)
            return
        }
        Log.i(TAG, "ACTION_TOGGLE connect — delegating to Flutter (VK TURN or no saved config)")
        AppLaunchHelper.bringToForeground(this)
        SingBoxPlugin.notifyConnectRequestedFromNotification()
    }

    private fun isVkTurnConfig(config: String): Boolean {
        val isVkBootstrap =
            config.contains("\"final\":\"direct\"") && !config.contains("wg-out-0")
        if (isVkBootstrap) return true
        return config.contains("wg-out-0") &&
            (config.contains("127.0.0.1") || config.contains("\"server\":\"127.0.0.1\""))
    }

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
        // Also write to SharedPreferences so START_STICKY restarts can restore the tunnel.
        persistVpnConfig(config, allowedApps, disallowedApps, splitMode)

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

                try {
                    VkTurnProxyNative.nativeSetVpnService(
                        this@SingBoxVpnService,
                        VkTurnProxyNative.activeNetworkHandle(this@SingBoxVpnService),
                    )
                    VkTurnProxyNative.markVpnServiceReady()
                } catch (e: Exception) {
                    Log.w(TAG, "VkTurnProxy nativeSetVpnService: ${e.message}")
                }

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
                VkTurnWgConfigLog.logFromSingBoxConfig(config, "startVpnTunnel")
                Log.i(TAG, ">>> commandServer.startOrReloadService()...")
                server.startOrReloadService(configWithLog, overrideOpts)
                Log.i(TAG, ">>> startOrReloadService() returned ✓")

                // Give the core 4 seconds to attempt connections, then dump its log.
                serviceScope.launch {
                    delay(4000)
                    dumpCoreLog(logFile)
                }

                isTunnelActive = true
                acquireTunnelWakeLock()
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
            reloadMutex.withLock {
                try {
                    val logFile = "${filesDir.absolutePath}/box.log"
                    val configWithLog = injectLogOutput(newConfig, logFile)
                    VkTurnWgConfigLog.logFromSingBoxConfig(newConfig, "reloadVpnConfig")
                    Log.i(TAG, ">>> reloadVpnConfig: calling startOrReloadService()")
                    commandServer?.startOrReloadService(
                        configWithLog,
                        lastOverrideOpts ?: OverrideOptions(),
                    )
                    lastReloadAtMs = SystemClock.elapsedRealtime()
                    Log.i(TAG, ">>> reloadVpnConfig done ✓")
                    completePendingReload(success = true)
                } catch (e: Exception) {
                    Log.e(TAG, "reloadVpnConfig failed: ${e.message}", e)
                    completePendingReload(success = false, error = e)
                }
            }
        }
    }

    private fun reloadLastVpnConfig() {
        val config = lastConfig ?: return
        reloadVpnConfig(config)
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
        if (!stopVpnInProgress.compareAndSet(false, true)) {
            Log.w(TAG, "stopVpnTunnel: already in progress — coalesced")
            return
        }
        disconnectWatchdog?.cancel()
        disconnectWatchdog = serviceScope.launch {
            delay(DISCONNECT_WATCHDOG_MS)
            if (lastNotificationStatus == "disconnecting") {
                Log.e(TAG, "disconnect watchdog — forcing disconnected")
                commandServer = null
                isTunnelActive = false
                cleanup()
                emitStatus("disconnected")
                stopVpnInProgress.set(false)
            }
        }
        serviceScope.launch {
            try {
                Log.i(TAG, ">>> stopVpnTunnel BEGIN (stopService=$stopService)")
                emitStatus("disconnecting")

                trafficJob?.cancel()
                trafficJob = null
                lastUploadBps = 0L
                lastDownloadBps = 0L

                val server = commandServer
                commandServer = null
                isTunnelActive = false

                // Close TUN immediately so the user sees disconnect without waiting
                // for sing-box closeService() (can block for many seconds).
                cleanup()
                emitStatus("disconnected")
                disconnectWatchdog?.cancel()
                Log.i(TAG, "=== VPN DISCONNECTED (TUN down) ===")

                serviceScope.launch {
                    try {
                        withContext(Dispatchers.IO) {
                            withTimeout(STOP_TUNNEL_TIMEOUT_MS) {
                                server?.closeService()
                                server?.close()
                            }
                        }
                    } catch (e: TimeoutCancellationException) {
                        Log.e(
                            TAG,
                            "stopVpnTunnel: sing-box close timed out after ${STOP_TUNNEL_TIMEOUT_MS}ms",
                        )
                    } catch (e: Exception) {
                        Log.e(TAG, "Error stopping CommandServer: ${e.message}", e)
                    } finally {
                        VkTurnProxyNative.resetVpnServiceReady()
                    }
                }

                if (stopService) {
                    // User explicitly stopped VPN — remove persisted config so a
                    // START_STICKY restart does not auto-reconnect.
                    clearPersistedVpnConfig()
                    lastConfig = null
                    stopSelf()
                } else {
                    // Soft disconnect (notification toggle): keep lastConfig in memory
                    // for Connect/Reconnect, but clear prefs so START_STICKY does not
                    // silently restore the tunnel while the user left it off.
                    clearPersistedVpnConfig()
                }
            } finally {
                stopVpnInProgress.set(false)
                if (lastNotificationStatus == "disconnecting") {
                    emitStatus("disconnected")
                }
            }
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

                // Refreshed every tick so the speed line is live. The expensive parts
                // (launch intent, PendingIntents, action icons) are cached, and an
                // unchanged line never reaches NotificationManager.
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

    private fun resolveNotificationStatus(): String = when {
        isTunnelActive -> "connected"
        stopVpnInProgress.get() -> "disconnecting"
        lastNotificationStatus == "connecting" ||
            lastNotificationStatus == "disconnecting" -> "disconnected"
        lastNotificationStatus.isNotEmpty() -> lastNotificationStatus
        else -> "disconnected"
    }

    /** Keeps FGS notification in sync without resetting to "connecting". */
    private fun ensureForeground(status: String) {
        if (!foregroundPromoted) {
            promoteForeground(status)
        }
    }

    private fun promoteForeground(status: String) {
        val notif = buildNotification(status)
        try {
            startForeground(NOTIFICATION_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            foregroundPromoted = true
            lastNotificationStatus = status
            Log.i(TAG, "startForeground() ✓ status=$status")
        } catch (e: Exception) {
            Log.e(TAG, "startForeground() failed: ${e.message}", e)
        }
    }

    // ── Helpers ───────────────────────────────────────────────────────────

    private fun emitStatus(status: String) {
        Log.i(TAG, "Status → $status")
        lastNotificationStatus = status
        statusCallback?.invoke(status)
        updateNotification(status)
    }

    // Notification pieces that never change. Resolving the launch intent and each
    // PendingIntent costs a binder round-trip, so they are built once instead of on
    // every traffic tick.
    private val notificationManager: NotificationManager by lazy {
        getSystemService(NOTIFICATION_SERVICE) as NotificationManager
    }

    private val openPendingIntent: PendingIntent? by lazy {
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE)
        }
    }

    private val togglePendingIntent: PendingIntent by lazy {
        PendingIntent.getService(
            this, 1,
            Intent(this, SingBoxVpnService::class.java).apply { action = ACTION_TOGGLE },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private val disconnectAction: Notification.Action by lazy {
        Notification.Action.Builder(
            Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel),
            getString(R.string.notif_action_disconnect),
            togglePendingIntent,
        ).build()
    }

    private val connectAction: Notification.Action by lazy {
        Notification.Action.Builder(
            Icon.createWithResource(this, android.R.drawable.ic_menu_upload),
            getString(R.string.notif_action_connect),
            togglePendingIntent,
        ).build()
    }

    /** Name of the connected server — shown as the notification title. */
    @Volatile private var currentServerName: String = ""

    /** status|text of the last posted notification — drops redundant notify() calls. */
    @Volatile private var lastNotificationKey: String? = null

    private fun updateNotification(status: String) {
        val text = notificationTextFor(status)
        val key = "$status|${notificationTitleFor(status)}|$text"
        if (key == lastNotificationKey) return
        lastNotificationKey = key
        notificationManager.notify(NOTIFICATION_ID, buildNotification(status, text))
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
    private fun notificationTextFor(status: String): String = when {
        status == "connected"      -> buildStatusLine()
        status == "connecting"     -> getString(R.string.notif_connecting)
        status == "disconnecting"  -> getString(R.string.notif_disconnecting)
        status.startsWith("error") -> getString(R.string.notif_error, status.removePrefix("error:"))
        status == "disconnected"   -> getString(R.string.notif_disconnected)
        else                       -> getString(R.string.notif_idle)
    }

    private fun buildNotification(
        status: String,
        contentText: String = notificationTextFor(status),
    ): Notification {
        val isConnected    = (status == "connected")
        val isDisconnected = (status == "disconnected")

        val builder = Notification.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setContentTitle(notificationTitleFor(status))
            .setContentText(contentText)
            .setSmallIcon(R.drawable.ic_notification)
            // Ongoing keeps notification visible and non-dismissible while connected
            // or while service is alive in standby (disconnected).
            .setOngoing(isConnected || isDisconnected)
            // Per-second speed updates must never re-alert.
            .setOnlyAlertOnce(true)
            .apply { openPendingIntent?.let { setContentIntent(it) } }

        when {
            isConnected    -> builder.addAction(disconnectAction)
            isDisconnected -> builder.addAction(connectAction)
        }

        return builder.build()
    }

    /** Connected server name while the tunnel is up/starting; app name otherwise. */
    private fun notificationTitleFor(status: String): String =
        if ((status == "connected" || status == "connecting") && currentServerName.isNotBlank()) {
            currentServerName
        } else {
            getString(R.string.notif_title)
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
        releaseTunnelWakeLock()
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
     * Injects `"output": logPath` into the log block. Keeps the config's log level
     * (info in production configs) — forcing debug on every reload floods disk I/O
     * and hurts throughput under load.
     */
    private fun injectLogOutput(config: String, logPath: String): String {
        val pattern = Regex(""""level"\s*:\s*"(info|debug|warn|error|trace)"""")
        val match = pattern.find(config)
        if (match == null) {
            Log.w(TAG, "injectLogOutput: pattern not found — config unchanged")
            return config
        }
        val level = match.groupValues[1]
        val replaced = config.replaceRange(
            match.range,
            """"level":"$level","output":"$logPath"""",
        )
        Log.d(TAG, "injectLogOutput: log → $logPath")
        return replaced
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
