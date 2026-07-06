package com.vpnapp

import android.content.Context
import android.util.Log
import com.hiddify.core.libbox.CommandClient
import com.hiddify.core.libbox.CommandClientHandler
import com.hiddify.core.libbox.CommandClientOptions
import com.hiddify.core.libbox.CommandServer
import com.hiddify.core.libbox.CommandServerHandler
import com.hiddify.core.libbox.ConnectionOwner
import com.hiddify.core.libbox.InterfaceUpdateListener
import com.hiddify.core.libbox.Libbox
import com.hiddify.core.libbox.LocalDNSTransport
import com.hiddify.core.libbox.NetworkInterfaceIterator
import com.hiddify.core.libbox.OutboundGroup
import com.hiddify.core.libbox.OutboundGroupIterator
import com.hiddify.core.libbox.OverrideOptions
import com.hiddify.core.libbox.PlatformInterface
import com.hiddify.core.libbox.SetupOptions
import com.hiddify.core.libbox.StringIterator
import com.hiddify.core.libbox.SystemProxyStatus
import com.hiddify.core.libbox.TunOptions
import com.hiddify.core.libbox.WIFIState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/**
 * Isolated sing-box instance for batch urltest probes.
 *
 * [CommandServer.start] must run once to bind command.sock; probe configs also
 * include a loopback-only mixed inbound. Urltest is triggered via
 * [Libbox.newStandaloneCommandClient]
 * (in-process, no persistent socket subscription). Delays are polled through a
 * short-lived group client with a connect timeout.
 */
object SingBoxEphemeralProxy {
    private const val TAG = "SingBoxEphemeralProxy"

    private const val PROBE_COMMAND_INBOUND_TAG = "probe-command"
    private const val PROBE_COMMAND_INBOUND_PORT = 10001
    private const val COMMAND_SOCK_NAME = "command.sock"
    private const val SOCKET_WAIT_MS = 10_000L
    private const val CONNECT_TIMEOUT_MS = 5_000L

    private val mutex = Mutex()
    private val stopScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var commandServer: CommandServer? = null
    private var commandServerStarted = false
    private var libboxReady = false
    private var commandSocketDir: String? = null

    suspend fun applyConfig(context: Context, configJson: String): Boolean =
        mutex.withLock {
            withContext(Dispatchers.IO) {
                if (SingBoxVpnService.isTunnelActive) {
                    throw IllegalStateException(
                        "VPN tunnel active — cannot start ephemeral proxy",
                    )
                }

                validateProbeConfig(configJson)
                ensureLibboxSetup(context)

                val server = commandServer ?: run {
                    val created = Libbox.newCommandServer(
                        EphemeralCommandHandler,
                        EphemeralPlatformInterface,
                    )
                    commandServer = created
                    created
                }

                ensureCommandServerStarted(server)

                server.startOrReloadService(configJson, OverrideOptions())

                val basePath = commandSocketDir
                    ?: throw IllegalStateException("Libbox base path not set")
                if (!waitForCommandSocket(basePath, SOCKET_WAIT_MS)) {
                    Log.w(TAG, "command.sock not ready after ${SOCKET_WAIT_MS}ms")
                    stopInternal()
                    return@withContext false
                }

                Log.d(TAG, "command.sock ready")
                Log.i(TAG, "applyConfig OK (${configJson.length} chars)")
                true
            }
        }

    suspend fun urlTestAllDelays(
        groupTag: String,
        outboundTags: List<String>,
        timeoutMs: Long,
    ): Map<String, Int> = mutex.withLock {
        withContext(Dispatchers.IO) {
            triggerUrlTestLocked(groupTag)
            pollUntilComplete(outboundTags, timeoutMs)
        }
    }

    suspend fun triggerUrlTest(groupTag: String) = mutex.withLock {
        withContext(Dispatchers.IO) {
            triggerUrlTestLocked(groupTag)
        }
    }

    suspend fun pollUrlTestDelays(outboundTags: List<String>): Map<String, Int> =
        mutex.withLock {
            withContext(Dispatchers.IO) {
                pollSnapshot(outboundTags)
            }
        }

    private fun triggerUrlTestLocked(groupTag: String) {
        if (commandServer == null) {
            throw IllegalStateException("Ephemeral proxy not started")
        }

        val basePath = commandSocketDir
            ?: throw IllegalStateException("Libbox base path not set")
        if (!waitForCommandSocket(basePath, SOCKET_WAIT_MS)) {
            throw IllegalStateException(
                "command.sock not found at $basePath/$COMMAND_SOCK_NAME",
            )
        }

        val standalone = Libbox.newStandaloneCommandClient()
        standalone.urlTest(groupTag)
        Log.d(TAG, "StandaloneCommandClient.urlTest($groupTag) OK")
    }

    private fun pollUntilComplete(
        outboundTags: List<String>,
        timeoutMs: Long,
    ): Map<String, Int> {
        val pending = outboundTags.toMutableSet()
        val results = HashMap<String, Int>()
        for (tag in outboundTags) {
            results[tag] = -1
        }

        val handler = object : CommandClientHandler {
            override fun clearLogs() {}

            override fun connected() {
                Log.d(TAG, "Group client connected")
            }

            override fun disconnected(message: String?) {
                Log.d(TAG, "Group client disconnected: $message")
            }

            override fun initializeClashMode(modes: StringIterator?, current: String?) {}

            override fun setDefaultLogLevel(level: Int) {}

            override fun updateClashMode(mode: String?) {}

            override fun writeConnectionEvents(
                events: com.hiddify.core.libbox.ConnectionEvents?,
            ) {}

            override fun writeGroups(groups: OutboundGroupIterator?) {
                if (groups == null) return
                while (groups.hasNext()) {
                    val group = groups.next() ?: continue
                    collectDelays(group, pending, results)
                }
            }

            override fun writeLogs(logs: com.hiddify.core.libbox.LogIterator?) {}

            override fun writeStatus(status: com.hiddify.core.libbox.StatusMessage?) {}
        }

        val options = CommandClientOptions().apply {
            addCommand(Libbox.CommandGroup)
        }
        val groupClient = Libbox.newCommandClient(handler, options)

        try {
            connectWithTimeout(groupClient, CONNECT_TIMEOUT_MS)

            val deadline = System.currentTimeMillis() + timeoutMs
            while (pending.isNotEmpty() && System.currentTimeMillis() < deadline) {
                Thread.sleep(300)
            }
        } finally {
            try {
                groupClient.disconnect()
            } catch (e: Exception) {
                Log.w(TAG, "groupClient.disconnect: ${e.message}")
            }
        }

        if (pending.isNotEmpty()) {
            Log.w(
                TAG,
                "urlTest timeout: ${pending.size} of ${outboundTags.size} outbounds pending",
            )
        }

        return results
    }

    private fun pollSnapshot(outboundTags: List<String>): Map<String, Int> {
        if (commandServer == null) return emptyMap()

        val basePath = commandSocketDir ?: return emptyMap()
        if (!waitForCommandSocket(basePath, SOCKET_WAIT_MS)) return emptyMap()

        val results = HashMap<String, Int>()
        for (tag in outboundTags) {
            results[tag] = -1
        }

        val latch = CountDownLatch(1)
        val handler = object : CommandClientHandler {
            override fun clearLogs() {}

            override fun connected() {}

            override fun disconnected(message: String?) {}

            override fun initializeClashMode(modes: StringIterator?, current: String?) {}

            override fun setDefaultLogLevel(level: Int) {}

            override fun updateClashMode(mode: String?) {}

            override fun writeConnectionEvents(
                events: com.hiddify.core.libbox.ConnectionEvents?,
            ) {}

            override fun writeGroups(groups: OutboundGroupIterator?) {
                if (groups == null) return
                while (groups.hasNext()) {
                    val group = groups.next() ?: continue
                    collectDelaysSnapshot(group, outboundTags, results)
                }
                latch.countDown()
            }

            override fun writeLogs(logs: com.hiddify.core.libbox.LogIterator?) {}

            override fun writeStatus(status: com.hiddify.core.libbox.StatusMessage?) {}
        }

        val options = CommandClientOptions().apply {
            addCommand(Libbox.CommandGroup)
        }
        val groupClient = Libbox.newCommandClient(handler, options)

        try {
            connectWithTimeout(groupClient, CONNECT_TIMEOUT_MS)
            latch.await(300, TimeUnit.MILLISECONDS)
        } catch (e: Exception) {
            Log.w(TAG, "pollSnapshot: ${e.message}")
        } finally {
            try {
                groupClient.disconnect()
            } catch (e: Exception) {
                Log.w(TAG, "pollSnapshot disconnect: ${e.message}")
            }
        }

        return results
    }

    suspend fun stop() = mutex.withLock {
        withContext(Dispatchers.IO) {
            stopInternal()
        }
    }

    private fun stopInternal() {
        try {
            commandServer?.closeService()
        } catch (e: Exception) {
            Log.w(TAG, "closeService: ${e.message}")
        }
        try {
            commandServer?.close()
        } catch (e: Exception) {
            Log.w(TAG, "close: ${e.message}")
        }
        commandServer = null
        commandServerStarted = false
        Log.i(TAG, "stopped")
    }

    private fun ensureCommandServerStarted(server: CommandServer) {
        if (commandServerStarted) return
        server.start()
        commandServerStarted = true
        Log.i(TAG, "CommandServer.start() OK")
    }

    private fun connectWithTimeout(client: CommandClient, timeoutMs: Long) {
        val latch = CountDownLatch(1)
        var connectError: Exception? = null
        val thread = Thread(
            {
                try {
                    client.connect()
                } catch (e: Exception) {
                    connectError = e
                } finally {
                    latch.countDown()
                }
            },
            "SingBoxEphemeralProxy-connect",
        )
        thread.start()
        if (!latch.await(timeoutMs, TimeUnit.MILLISECONDS)) {
            throw TimeoutException(
                "CommandClient.connect() timed out after ${timeoutMs}ms",
            )
        }
        connectError?.let { throw it }
    }

    private fun waitForCommandSocket(basePath: String, timeoutMs: Long): Boolean {
        val sock = File(basePath, COMMAND_SOCK_NAME)
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            if (sock.exists()) return true
            Thread.sleep(50)
        }
        return sock.exists()
    }

    private fun collectDelays(
        group: OutboundGroup,
        pending: MutableSet<String>,
        results: MutableMap<String, Int>,
    ) {
        val items = group.items
        while (items.hasNext()) {
            val item = items.next() ?: continue
            val tag = item.tag ?: continue
            if (!pending.contains(tag)) continue
            val delay = item.urlTestDelay
            // 0 = not measured yet; 65535 = UINT16_MAX urltest failure sentinel
            if (delay > 0 && delay < 65535) {
                results[tag] = delay
                pending.remove(tag)
            }
        }
    }

    private fun collectDelaysSnapshot(
        group: OutboundGroup,
        outboundTags: List<String>,
        results: MutableMap<String, Int>,
    ) {
        val tagSet = outboundTags.toSet()
        val items = group.items
        while (items.hasNext()) {
            val item = items.next() ?: continue
            val tag = item.tag ?: continue
            if (!tagSet.contains(tag)) continue
            val delay = item.urlTestDelay
            if (delay > 0 && delay < 65535) {
                results[tag] = delay
            }
        }
    }

    private fun ensureLibboxSetup(context: Context) {
        if (libboxReady) return
        val basePath = context.filesDir.absolutePath
        commandSocketDir = basePath
        val setupOpts = SetupOptions().apply {
            setBasePath(basePath)
            setWorkingPath(basePath)
            setTempPath(context.cacheDir.absolutePath)
            setFixAndroidStack(true)
        }
        Libbox.setup(setupOpts)
        libboxReady = true
        Log.i(TAG, "Libbox.setup OK basePath=$basePath")
    }

    private fun validateProbeConfig(configJson: String) {
        val root = JSONObject(configJson)
        if (!root.has("inbounds")) return

        val inbounds = root.optJSONArray("inbounds") ?: JSONArray()
        for (i in 0 until inbounds.length()) {
            val inbound = inbounds.optJSONObject(i) ?: continue
            val type = inbound.optString("type", "")
            when (type) {
                "tun" -> throw IllegalArgumentException(
                    "Probe config must not contain tun inbound",
                )
                "mixed" -> {
                    val tag = inbound.optString("tag", "")
                    val listen = inbound.optString("listen", "")
                    val port = inbound.optInt("listen_port", -1)
                    val allowed =
                        tag == PROBE_COMMAND_INBOUND_TAG &&
                            listen == "127.0.0.1" &&
                            port == PROBE_COMMAND_INBOUND_PORT
                    if (!allowed) {
                        throw IllegalArgumentException(
                            "Probe config mixed inbound must be loopback " +
                                "$PROBE_COMMAND_INBOUND_TAG:$PROBE_COMMAND_INBOUND_PORT",
                        )
                    }
                }
            }
        }
    }

    private object EphemeralCommandHandler : CommandServerHandler {
        override fun serviceReload() {
            Log.d(TAG, "serviceReload()")
        }

        override fun serviceStop() {
            Log.d(TAG, "serviceStop()")
            stopScope.launch {
                stop()
            }
        }

        override fun setSystemProxyEnabled(enabled: Boolean) {}

        override fun getSystemProxyStatus(): SystemProxyStatus =
            SystemProxyStatus().apply {
                setAvailable(false)
                setEnabled(false)
            }

        override fun writeDebugMessage(message: String) {
            Log.d("Libbox", message)
        }
    }

    private object EphemeralPlatformInterface : PlatformInterface {
        override fun openTun(options: TunOptions): Int {
            throw UnsupportedOperationException("Probe config must not request TUN")
        }

        override fun autoDetectInterfaceControl(fd: Int) {}

        override fun usePlatformAutoDetectInterfaceControl(): Boolean = true

        override fun useProcFS(): Boolean = false

        override fun getInterfaces(): NetworkInterfaceIterator =
            object : NetworkInterfaceIterator {
                override fun hasNext(): Boolean = false
                override fun next(): com.hiddify.core.libbox.NetworkInterface? = null
            }

        override fun clearDNSCache() {}

        override fun sendNotification(notification: com.hiddify.core.libbox.Notification?) {}

        override fun startDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {}

        override fun closeDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {}

        override fun findConnectionOwner(
            ipProtocol: Int,
            sourceAddress: String,
            sourcePort: Int,
            destinationAddress: String,
            destinationPort: Int,
        ): ConnectionOwner = ConnectionOwner()

        override fun localDNSTransport(): LocalDNSTransport? = null

        override fun readWIFIState(): WIFIState? = null

        override fun includeAllNetworks(): Boolean = false

        override fun underNetworkExtension(): Boolean = false

        override fun systemCertificates(): StringIterator? = null
    }
}
