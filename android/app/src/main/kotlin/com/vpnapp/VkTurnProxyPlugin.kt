package com.vpnapp

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean

class VkTurnProxyPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware {

    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private var events: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activity: Activity? = null

    // Coalesce rapid native status callbacks: at most one pending post on the main
    // handler at any given time. The Go library may call the listener thousands of
    // times per second (one per TURN stream heartbeat), each call allocating a lambda
    // that queues on the main looper. Without coalescing this floods the handler
    // queue and causes an OutOfMemoryError in ~5 minutes of VPN activity.
    private val statusPostPending = AtomicBoolean(false)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel = MethodChannel(binding.binaryMessenger, CHANNEL)
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel.setStreamHandler(this)

        appContext = binding.applicationContext

        VkTurnProxyNative.setStatusListener {
            // Only enqueue a post if none is already waiting — prevents lambda
            // accumulation when the Go library fires callbacks faster than the
            // main thread can process them.
            if (statusPostPending.compareAndSet(false, true)) {
                mainHandler.post {
                    statusPostPending.set(false)
                    emitStatus()
                    maybeHeadlessCaptcha()
                }
            }
        }

        VkTurnNetworkWatcher.start(binding.applicationContext)
        instance = this
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        VkTurnProxyNative.setStatusListener(null)
        VkTurnNetworkWatcher.stop(binding.applicationContext)
        if (instance === this) instance = null
        if (appContext === binding.applicationContext) appContext = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val args = call.arguments as Map<*, *>
                val ctx = try {
                    requireAppContext()
                } catch (e: Exception) {
                    result.error("START_FAILED", e.message, null)
                    return
                }
                Thread {
                    try {
                        startTurnInternal(ctx, args)
                        mainHandler.post {
                            emitStatus()
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        mainHandler.post { result.error("START_FAILED", e.message, null) }
                    }
                }.apply { isDaemon = true }.start()
            }

            "stop" -> {
                Thread {
                    stopTurnInternal()
                    mainHandler.post { result.success(true) }
                }.apply { isDaemon = true }.start()
            }

            "enableNetworkMonitoring" -> {
                try {
                    VkTurnNetworkWatcher.enableMonitoring(requireAppContext())
                    result.success(true)
                } catch (e: Exception) {
                    result.error("NO_CONTEXT", e.message, null)
                }
            }

            "getStatus" -> {
                try {
                    result.success(VkTurnProxyNative.nativeGetStatusJson())
                } catch (e: Exception) {
                    result.error("STATUS_FAILED", e.message, null)
                }
            }

            "reattachVpnProtect" -> {
                val svc = SingBoxVpnService.runningInstance
                if (svc == null) {
                    result.error("NO_VPN", "VpnService not running", null)
                    return
                }
                try {
                    val networkHandle = VkTurnProxyNative.activeNetworkHandle(requireAppContext())
                    VkTurnProxyNative.nativeSetVpnService(svc, networkHandle)
                    Log.i(TAG, "reattachVpnProtect OK (relay kept alive)")
                    result.success(true)
                } catch (e: Exception) {
                    result.error("REATTACH_FAILED", e.message, null)
                }
            }

            "submitCaptchaToken" -> {
                val token = call.argument<String>("token")
                if (token.isNullOrBlank()) {
                    result.error("INVALID_TOKEN", "Captcha token is required", null)
                    return
                }
                try {
                    val ok = VkTurnProxyNative.nativeSubmitCaptchaToken(token)
                    mainHandler.post {
                        if (ok) {
                            emitStatus()
                            result.success(true)
                        } else {
                            result.error("SUBMIT_FAILED", "No captcha waiter active", null)
                        }
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        result.error("SUBMIT_FAILED", e.message, null)
                    }
                }
            }

            "showCaptchaNotification" -> {
                try {
                    VkCaptchaNotificationHelper.show(requireAppContext())
                    result.success(true)
                } catch (e: Exception) {
                    result.error("NO_CONTEXT", e.message, null)
                }
            }

            "dismissCaptchaNotification" -> {
                try {
                    VkCaptchaNotificationHelper.dismiss(requireAppContext())
                    result.success(true)
                } catch (e: Exception) {
                    result.error("NO_CONTEXT", e.message, null)
                }
            }

            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        this.events = events
        mainHandler.post { emitStatus() }
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    private fun emitStatus() {
        val sink = events ?: return
        try {
            val json = VkTurnProxyNative.nativeGetStatusJson()
            sink.success(json)
        } catch (e: Exception) {
            sink.error("STATUS", e.message, null)
        }
    }

    /**
     * Drive the headless captcha solver from the native status. Runs on every
     * status change regardless of whether Flutter has an event sink or the app
     * is foregrounded, so captchas are auto-solved even in the background.
     */
    private fun maybeHeadlessCaptcha() {
        val ctx = appContext ?: return
        val json = try {
            VkTurnProxyNative.nativeGetStatusJson()
        } catch (e: Exception) {
            return
        }
        val obj = try {
            org.json.JSONObject(json)
        } catch (e: Exception) {
            return
        }
        val state = obj.optString("state")
        val uri = obj.optString("redirect_uri")
        if (state == "captcha_required" && uri.isNotEmpty()) {
            VkCaptchaHeadlessSolver.solve(ctx, uri)
        } else if (state != "captcha_required") {
            VkCaptchaHeadlessSolver.cancel()
        }
    }

    private fun emitNetworkRestartEvent() {
        val sink = events ?: return
        sink.success("""{"event":"network_restart"}""")
    }

    fun onTurnNetworkRestarted() {
        mainHandler.post {
            emitNetworkRestartEvent()
            emitStatus()
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    private fun requireAppContext(): Context =
        appContext ?: activity?.applicationContext
            ?: throw IllegalStateException("Application context not available")

    private fun normalizeSessionId(raw: String): String =
        raw.trim().replace("-", "")

    private fun startTurnInternal(context: Context, args: Map<*, *>) {
        synchronized(turnLifecycleLock) {
            performNativeStop()
            lastStartArgs = HashMap(args)

            Thread.sleep(STOP_SETTLE_MS)

            val networkHandle = VkTurnProxyNative.activeNetworkHandle(context)
            VkTurnProxyNative.nativeInitAndroid(context, networkHandle)

            val vpnService = SingBoxVpnService.runningInstance
            if (vpnService != null) {
                VkTurnProxyNative.nativeSetVpnService(vpnService, networkHandle)
                Log.i(TAG, "VK TURN start with VpnService.protect")
            } else {
                Log.i(
                    TAG,
                    "VK TURN start pre-VPN (no protect yet — auth uses physical network)",
                )
            }

            try {
                invokeNativeStart(context, args, networkHandle)
                isTurnRunning = true
                Log.i(TAG, "VK TURN started peer=${args["peerAddr"]} listen=${args["listenAddr"]}")
            } catch (e: Exception) {
                isTurnRunning = false
                throw e
            }
        }
    }

    private fun stopTurnInternal() {
        synchronized(turnLifecycleLock) {
            performNativeStop()
            isTurnRunning = false
            lastStartArgs = null
            VkTurnNetworkWatcher.disableMonitoring()
        }
    }

    private fun performNativeStop() {
        // Tear down any in-flight headless captcha solve so it can't keep
        // submitting tokens (and re-triggering captcha_required) after stop.
        VkCaptchaHeadlessSolver.cancel()
        VkTurnProxyNative.nativeStop()
        Thread.sleep(STOP_SETTLE_MS)
    }

    private fun invokeNativeStart(context: Context, args: Map<*, *>, networkHandle: Long) {
        val basePort = (args["listenBasePort"] as? Number)?.toInt() ?: 9000
        val parallel = (args["streamCount"] as? Number)?.toInt()
            ?: (args["parallelTunnels"] as? Number)?.toInt()
            ?: 8
        VkTurnPortProbe.findListenPoolConflict(context, basePort, parallel)?.let { conflict ->
            throw IllegalStateException(
                VkTurnPortProbe.formatConflictError(conflict, basePort, parallel),
            )
        }

        VkTurnProxyNative.nativeStart(
            vkLink = args["vkLink"] as? String ?: "",
            peerAddr = args["peerAddr"] as? String ?: "",
            sessionIdHex = normalizeSessionId(args["sessionId"] as? String ?: ""),
            listenAddr = args["listenAddr"] as? String ?: "127.0.0.1:9000",
            turnHost = args["turnHost"] as? String ?: "",
            turnPort = args["turnPort"] as? String ?: "",
            streamCount = (args["streamCount"] as? Number)?.toInt()
                ?: (args["parallelTunnels"] as? Number)?.toInt()
                ?: 8,
            useWb = args["useWb"] as? Boolean ?: false,
            useUdp = args["useUdp"] as? Boolean ?: false,
            noDtls = args["noDtls"] as? Boolean ?: false,
            v1 = args["v1"] as? Boolean ?: false,
            manualCaptcha = args["manualCaptcha"] as? Boolean ?: false,
            debug = args["debug"] as? Boolean ?: false,
            networkHandle = networkHandle,
        )
    }

    companion object {
        private const val TAG = "VkTurnProxyPlugin"
        private const val CHANNEL = "com.vpnapp/vk_turn_proxy"
        private const val EVENT_CHANNEL = "com.vpnapp/vk_turn_proxy/events"
        private const val STOP_SETTLE_MS = 400L
        private const val STREAM0_WAIT_MS = 120_000L
        private val turnLifecycleLock = Any()

        @Volatile
        var isTurnRunning: Boolean = false
            private set

        @Volatile
        private var lastStartArgs: Map<*, *>? = null

        @Volatile
        private var appContext: Context? = null

        fun restartTurn(context: Context, networkHandle: Long): Boolean {
            val args = lastStartArgs ?: return false
            val app = context.applicationContext
            return synchronized(turnLifecycleLock) {
                try {
                    VkTurnProxyNative.nativeNotifyNetworkChange()
                    performNativeStopStatic()
                    VkTurnProxyNative.nativeInitAndroid(app, networkHandle)
                    SingBoxVpnService.runningInstance?.let { svc ->
                        VkTurnProxyNative.nativeSetVpnService(svc, networkHandle)
                    }
                    invokeNativeStartStatic(app, args, networkHandle)
                    isTurnRunning = true
                    if (SingBoxVpnService.isTunnelActive) {
                        if (waitForStream0Ready()) {
                            SingBoxVpnService.reloadLastConfig()
                            Log.i(TAG, "native reloadVpn after TURN network restart")
                        } else {
                            Log.w(TAG, "stream 0 not ready — skipped native reloadVpn")
                        }
                    }
                    notifyTurnNetworkRestarted()
                    true
                } catch (e: Exception) {
                    Log.e(TAG, "restartTurn failed: ${e.message}", e)
                    false
                }
            }
        }

        private fun performNativeStopStatic() {
            VkCaptchaHeadlessSolver.cancel()
            VkTurnProxyNative.nativeStop()
            Thread.sleep(STOP_SETTLE_MS)
        }

        private fun waitForStream0Ready(timeoutMs: Long = STREAM0_WAIT_MS): Boolean {
            val deadline = System.currentTimeMillis() + timeoutMs
            while (System.currentTimeMillis() < deadline) {
                try {
                    val json = JSONObject(VkTurnProxyNative.nativeGetStatusJson())
                    val ready = json.optInt("ready_streams", 0)
                    val listen = json.optString("listen_addr", "")
                    if (ready >= 1 && listen.isNotEmpty()) {
                        return true
                    }
                } catch (_: Exception) {
                }
                Thread.sleep(250)
            }
            return false
        }

        fun notifyTurnNetworkRestarted() {
            instance?.onTurnNetworkRestarted()
        }

        @Volatile
        private var instance: VkTurnProxyPlugin? = null

        private fun invokeNativeStartStatic(
            context: Context,
            args: Map<*, *>,
            networkHandle: Long,
        ) {
            val basePort = (args["listenBasePort"] as? Number)?.toInt() ?: 9000
            val parallel = (args["streamCount"] as? Number)?.toInt()
                ?: (args["parallelTunnels"] as? Number)?.toInt()
                ?: 8
            VkTurnPortProbe.findListenPoolConflict(context, basePort, parallel)?.let { conflict ->
                throw IllegalStateException(
                    VkTurnPortProbe.formatConflictError(conflict, basePort, parallel),
                )
            }
            VkTurnProxyNative.nativeStart(
                vkLink = args["vkLink"] as? String ?: "",
                peerAddr = args["peerAddr"] as? String ?: "",
                sessionIdHex = (args["sessionId"] as? String)?.trim()?.replace("-", "") ?: "",
                listenAddr = args["listenAddr"] as? String ?: "127.0.0.1:9000",
                turnHost = args["turnHost"] as? String ?: "",
                turnPort = args["turnPort"] as? String ?: "",
                streamCount = (args["streamCount"] as? Number)?.toInt()
                    ?: (args["parallelTunnels"] as? Number)?.toInt()
                    ?: 8,
                useWb = args["useWb"] as? Boolean ?: false,
                useUdp = args["useUdp"] as? Boolean ?: false,
                noDtls = args["noDtls"] as? Boolean ?: false,
                v1 = args["v1"] as? Boolean ?: false,
                manualCaptcha = args["manualCaptcha"] as? Boolean ?: false,
                debug = args["debug"] as? Boolean ?: false,
                networkHandle = networkHandle,
            )
        }
    }
}
