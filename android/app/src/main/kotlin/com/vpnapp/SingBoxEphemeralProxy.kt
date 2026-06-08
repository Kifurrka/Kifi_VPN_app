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
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

/**
 * Isolated sing-box instance for batch urltest probes.
 * Config must have empty inbounds — no TUN, no mixed, no traffic capture.
 */
object SingBoxEphemeralProxy {
    private const val TAG = "SingBoxEphemeralProxy"

    private val mutex = Mutex()
    private var commandServer: CommandServer? = null
    private var libboxReady = false

    suspend fun applyConfig(context: Context, configJson: String): Boolean =
        mutex.withLock {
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

            server.startOrReloadService(configJson, OverrideOptions())
            Log.i(TAG, "applyConfig OK (${configJson.length} chars)")
            true
        }

    suspend fun urlTestAllDelays(
        groupTag: String,
        outboundTags: List<String>,
        timeoutMs: Long,
    ): Map<String, Int> = mutex.withLock {
        val server = commandServer
            ?: throw IllegalStateException("Ephemeral proxy not started")

        val pending = outboundTags.toMutableSet()
        val results = HashMap<String, Int>()
        for (tag in outboundTags) {
            results[tag] = -1
        }

        val handler = object : CommandClientHandler {
            override fun clearLogs() {}

            override fun connected() {
                Log.d(TAG, "CommandClient connected")
            }

            override fun disconnected(message: String?) {
                Log.d(TAG, "CommandClient disconnected: $message")
            }

            override fun initializeClashMode(modes: StringIterator?, current: String?) {}

            override fun setDefaultLogLevel(level: Int) {}

            override fun updateClashMode(mode: String?) {}

            override fun writeConnectionEvents(events: com.hiddify.core.libbox.ConnectionEvents?) {}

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
        val client = Libbox.newCommandClient(handler, options)

        try {
            client.connect()
            client.urlTest(groupTag)

            val deadline = System.currentTimeMillis() + timeoutMs
            while (pending.isNotEmpty() && System.currentTimeMillis() < deadline) {
                Thread.sleep(100)
            }
        } finally {
            try {
                client.disconnect()
            } catch (e: Exception) {
                Log.w(TAG, "client.disconnect: ${e.message}")
            }
        }

        results
    }

    suspend fun stop() = mutex.withLock { stopInternal() }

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
        Log.i(TAG, "stopped")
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
            if (delay > 0) {
                results[tag] = delay
                pending.remove(tag)
            }
        }
    }

    private fun ensureLibboxSetup(context: Context) {
        if (libboxReady) return
        val setupOpts = SetupOptions().apply {
            setBasePath(context.filesDir.absolutePath)
            setWorkingPath(context.filesDir.absolutePath)
            setTempPath(context.cacheDir.absolutePath)
            setFixAndroidStack(true)
        }
        Libbox.setup(setupOpts)
        libboxReady = true
        Log.i(TAG, "Libbox.setup OK")
    }

    private fun validateProbeConfig(configJson: String) {
        val root = JSONObject(configJson)
        if (!root.has("inbounds")) return

        val inbounds = root.optJSONArray("inbounds") ?: JSONArray()
        for (i in 0 until inbounds.length()) {
            val inbound = inbounds.optJSONObject(i) ?: continue
            val type = inbound.optString("type", "")
            if (type == "tun" || type == "mixed") {
                throw IllegalArgumentException(
                    "Probe config must not contain $type inbound",
                )
            }
        }
    }

    private object EphemeralCommandHandler : CommandServerHandler {
        override fun serviceReload() {
            Log.d(TAG, "serviceReload()")
        }

        override fun serviceStop() {
            Log.d(TAG, "serviceStop()")
            stopInternal()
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
