package com.vpnapp

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.io.File
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Flutter plugin that bridges the Dart layer to [SingBoxVpnService].
 *
 * Channels:
 *   MethodChannel  "com.vpnapp/singbox"         — startVpn, stopVpn, getStatus
 *   EventChannel   "com.vpnapp/singbox/status"   — VPN status stream
 *   EventChannel   "com.vpnapp/singbox/traffic"  — Traffic stats stream
 *
 * ── Logcat filter ──────────────────────────────────────────────────
 *   adb logcat -s VLESS_VPN_PLUGIN:V VLESS_VPN_SERVICE:V flutter:V
 * ───────────────────────────────────────────────────────────────────
 */
class SingBoxPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {

    private lateinit var methodChannel: MethodChannel
    private lateinit var statusEventChannel: EventChannel
    private lateinit var trafficEventChannel: EventChannel
    private var installedAppsChannel: InstalledAppsChannel? = null

    private var statusEventSink: EventChannel.EventSink? = null
    private var trafficEventSink: EventChannel.EventSink? = null

    private var activity: Activity? = null
    private var currentStatus: String = "disconnected"
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pluginScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    companion object {
        private const val TAG = "VLESS_VPN_PLUGIN"
        private const val VPN_PERMISSION_REQUEST_CODE = 7890

        @Volatile private var instance: SingBoxPlugin? = null

        /** Called from [MainActivity.onResume] to reconcile UI with tunnel state. */
        fun onAppResumed() {
            instance?.syncStatusToFlutter()
        }
    }

    /** Reconciles cached status with the live tunnel state from the service. */
    private fun resolveLiveStatus(): String = when {
        SingBoxVpnService.isTunnelActive -> "connected"
        currentStatus == "connecting" ||
            currentStatus == "disconnecting" ||
            currentStatus.startsWith("error") -> currentStatus
        else -> "disconnected"
    }

    private fun emitStatusToFlutter(status: String) {
        currentStatus = status
        val sink = statusEventSink ?: return
        mainHandler.post { sink.success(status) }
    }

    // ── FlutterPlugin ────────────────────────────────────────────────────

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        Log.i(TAG, "=== SingBoxPlugin attached to engine ===")
        instance = this
        installedAppsChannel = InstalledAppsChannel(binding)

        val messenger = binding.binaryMessenger

        methodChannel = MethodChannel(messenger, "com.vpnapp/singbox")
        methodChannel.setMethodCallHandler(this)
        Log.d(TAG, "MethodChannel ready: com.vpnapp/singbox")

        // ── Status EventChannel ──────────────────────────────────────────
        statusEventChannel = EventChannel(messenger, "com.vpnapp/singbox/status")
        statusEventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                statusEventSink = sink
                val liveStatus = resolveLiveStatus()
                Log.d(TAG, "Status EventChannel: onListen | cached=$currentStatus live=$liveStatus")
                currentStatus = liveStatus
                mainHandler.post { sink?.success(liveStatus) }
            }

            override fun onCancel(arguments: Any?) {
                Log.d(TAG, "Status EventChannel: onCancel")
                statusEventSink = null
            }
        })

        // ── Traffic EventChannel ─────────────────────────────────────────
        trafficEventChannel = EventChannel(messenger, "com.vpnapp/singbox/traffic")
        trafficEventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                Log.d(TAG, "Traffic EventChannel: onListen")
                trafficEventSink = sink
            }

            override fun onCancel(arguments: Any?) {
                Log.d(TAG, "Traffic EventChannel: onCancel")
                trafficEventSink = null
            }
        })

        // Keep callbacks registered for the whole engine lifetime so notification
        // toggles update Flutter even when Activity is in the background.
        SingBoxVpnService.statusCallback = { status ->
            Log.i(TAG, "StatusCallback fired → '$status'")
            emitStatusToFlutter(status)
        }
        SingBoxVpnService.trafficCallback = { upload, download ->
            trafficEventSink?.let { sink ->
                mainHandler.post {
                    sink.success(mapOf("upload" to upload, "download" to download))
                }
            }
        }

        Log.d(TAG, "All channels initialized")
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        Log.i(TAG, "=== SingBoxPlugin detached from engine ===")
        if (instance === this) instance = null
        methodChannel.setMethodCallHandler(null)
        statusEventChannel.setStreamHandler(null)
        trafficEventChannel.setStreamHandler(null)
        SingBoxVpnService.statusCallback = null
        SingBoxVpnService.trafficCallback = null
        installedAppsChannel?.dispose()
        installedAppsChannel = null
    }

    // ── MethodCallHandler ────────────────────────────────────────────────

    override fun onMethodCall(call: MethodCall, result: Result) {
        Log.i(TAG, ">>> onMethodCall: ${call.method}")

        when (call.method) {
            "startVpn" -> {
                val config       = call.argument<String>("config")
                val allowedApps  = call.argument<List<String>>("allowedApps")
                val disallowedApps = call.argument<List<String>>("disallowedApps")
                val splitMode    = call.argument<String>("splitMode") ?: "none"

                Log.i(TAG, "  startVpn args:")
                Log.i(TAG, "    config length    : ${config?.length ?: "NULL"}")
                Log.i(TAG, "    splitMode        : $splitMode")
                Log.i(TAG, "    allowedApps      : ${allowedApps?.size ?: 0} apps")
                Log.i(TAG, "    disallowedApps   : ${disallowedApps?.size ?: 0} apps")

                if (config == null) {
                    Log.e(TAG, "startVpn: config argument is null — returning error")
                    result.error("INVALID_ARG", "config is required", null)
                    return
                }
                startVpn(config, allowedApps, disallowedApps, splitMode, result)
            }

            "stopVpn" -> {
                Log.i(TAG, "  stopVpn requested")
                stopVpn(result)
            }

            "getStatus" -> {
                val liveStatus = resolveLiveStatus()
                currentStatus = liveStatus
                Log.d(TAG, "  getStatus → '$liveStatus'")
                result.success(liveStatus)
            }

            "reloadVpn" -> {
                val config = call.argument<String>("config")
                if (config == null) {
                    result.error("INVALID_ARG", "config is required for reloadVpn", null)
                    return
                }
                Log.i(TAG, "  reloadVpn: sending ACTION_RELOAD to service (${config.length} chars)")
                val ctx = activity
                if (ctx == null) {
                    result.error("NO_ACTIVITY", "Activity not available", null)
                    return
                }
                val intent = Intent(ctx, SingBoxVpnService::class.java).apply {
                    action = SingBoxVpnService.ACTION_RELOAD
                    putExtra(SingBoxVpnService.EXTRA_CONFIG, config)
                }
                ctx.startService(intent)
                result.success(null)
            }

            "getCoreLog" -> {
                val ctx = activity
                if (ctx == null) {
                    result.error("NO_ACTIVITY", "Activity not available", null)
                    return
                }
                val logFile = File(ctx.filesDir, "box.log")
                if (!logFile.exists()) {
                    Log.d(TAG, "  getCoreLog: box.log not found")
                    result.success("")
                    return
                }
                val lines = logFile.readLines()
                val tail = if (lines.size > 500) lines.takeLast(500) else lines
                Log.d(TAG, "  getCoreLog: returning ${tail.size} lines")
                result.success(tail.joinToString("\n"))
            }

            "applyEphemeralProxy" -> {
                val config = call.argument<String>("config")
                if (config == null) {
                    result.error("INVALID_ARG", "config is required", null)
                    return
                }

                val ctx = activity?.applicationContext
                if (ctx == null) {
                    result.error("NO_ACTIVITY", "Activity not available", null)
                    return
                }

                pluginScope.launch {
                    val ok = SingBoxEphemeralProxy.applyConfig(
                        context = ctx,
                        configJson = config,
                    )
                    mainHandler.post { result.success(ok) }
                }
            }

            "stopEphemeralProxy" -> {
                pluginScope.launch {
                    SingBoxEphemeralProxy.stop()
                    mainHandler.post { result.success(null) }
                }
            }

            "urlTestAllDelays" -> {
                val groupTag = call.argument<String>("groupTag")
                val outboundTags = call.argument<List<String>>("outboundTags")
                val timeoutMs = call.argument<Int>("timeoutMs") ?: 30_000
                if (groupTag == null || outboundTags == null) {
                    result.error(
                        "INVALID_ARG",
                        "groupTag and outboundTags are required",
                        null,
                    )
                    return
                }

                pluginScope.launch {
                    try {
                        val delays = SingBoxEphemeralProxy.urlTestAllDelays(
                            groupTag = groupTag,
                            outboundTags = outboundTags,
                            timeoutMs = timeoutMs.toLong(),
                        )
                        mainHandler.post { result.success(delays) }
                    } catch (e: Exception) {
                        Log.e(TAG, "urlTestAllDelays failed: ${e.message}", e)
                        mainHandler.post {
                            result.error("URLTEST_FAILED", e.message, null)
                        }
                    }
                }
            }

            else -> {
                Log.w(TAG, "  notImplemented: ${call.method}")
                result.notImplemented()
            }
        }
    }

    // ── VPN start/stop ───────────────────────────────────────────────────

    private fun startVpn(
        config: String,
        allowedApps: List<String>?,
        disallowedApps: List<String>?,
        splitMode: String,
        result: Result,
    ) {
        val ctx = activity
        if (ctx == null) {
            Log.e(TAG, "startVpn: activity is null — cannot start VPN")
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }

        // Check VPN permission
        Log.d(TAG, "Calling VpnService.prepare()...")
        val vpnIntent = VpnService.prepare(ctx)
        if (vpnIntent != null) {
            Log.i(TAG, "VPN permission NOT yet granted — launching permission dialog")
            Log.d(TAG, "Storing pending state for after permission grant")
            pendingResult       = result
            pendingConfig       = config
            pendingAllowedApps  = allowedApps
            pendingDisallowedApps = disallowedApps
            pendingSplitMode    = splitMode
            ctx.startActivityForResult(vpnIntent, VPN_PERMISSION_REQUEST_CODE)
            return
        }

        Log.i(TAG, "VPN permission already granted — launching service directly")
        launchVpnService(ctx, config, allowedApps, disallowedApps, splitMode)
        result.success(null)
    }

    private fun launchVpnService(
        ctx: Activity,
        config: String,
        allowedApps: List<String>?,
        disallowedApps: List<String>?,
        splitMode: String,
    ) {
        Log.i(TAG, "launchVpnService | splitMode=$splitMode | allowed=${allowedApps?.size ?: 0} | disallowed=${disallowedApps?.size ?: 0}")
        val intent = Intent(ctx, SingBoxVpnService::class.java).apply {
            action = SingBoxVpnService.ACTION_START
            putExtra(SingBoxVpnService.EXTRA_CONFIG, config)
            allowedApps?.let    { putExtra(SingBoxVpnService.EXTRA_ALLOWED_APPS, it.toTypedArray()) }
            disallowedApps?.let { putExtra(SingBoxVpnService.EXTRA_DISALLOWED_APPS, it.toTypedArray()) }
            putExtra(SingBoxVpnService.EXTRA_SPLIT_MODE, splitMode)
        }
        Log.d(TAG, "Starting foreground service...")
        ctx.startForegroundService(intent)
        Log.i(TAG, "startForegroundService() called ✓")
    }

    private fun stopVpn(result: Result) {
        val ctx = activity
        if (ctx == null) {
            Log.e(TAG, "stopVpn: activity is null")
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }
        // Soft disconnect — same path as the notification "Отключить" button.
        // Service stays alive so the notification can show "Подключить".
        Log.i(TAG, "Sending DISCONNECT action to VPN service")
        val intent = Intent(ctx, SingBoxVpnService::class.java).apply {
            action = SingBoxVpnService.ACTION_DISCONNECT
        }
        ctx.startService(intent)
        result.success(null)
        Log.d(TAG, "stopVpn: result.success(null) sent")
    }

    // ── VPN permission result ────────────────────────────────────────────

    private var pendingResult:        Result? = null
    private var pendingConfig:        String? = null
    private var pendingAllowedApps:   List<String>? = null
    private var pendingDisallowedApps: List<String>? = null
    private var pendingSplitMode:     String = "none"

    private val activityResultListener =
        object : io.flutter.plugin.common.PluginRegistry.ActivityResultListener {
            override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
                if (requestCode != VPN_PERMISSION_REQUEST_CODE) return false

                Log.i(TAG, "VPN permission dialog result | resultCode=$resultCode (${if (resultCode == Activity.RESULT_OK) "OK" else "CANCELLED"})")

                val res = pendingResult ?: run {
                    Log.w(TAG, "onActivityResult: pendingResult is null — ignoring")
                    return true
                }
                pendingResult = null

                if (resultCode == Activity.RESULT_OK) {
                    val ctx    = activity ?: run { res.error("NO_ACTIVITY", "Activity gone", null); return true }
                    val cfg    = pendingConfig ?: run { res.error("NO_CONFIG", "Pending config lost", null); return true }
                    Log.i(TAG, "VPN permission GRANTED — launching service")
                    launchVpnService(ctx, cfg, pendingAllowedApps, pendingDisallowedApps, pendingSplitMode)
                    res.success(null)
                } else {
                    Log.w(TAG, "VPN permission DENIED by user")
                    res.error("VPN_PERMISSION_DENIED", "User denied VPN permission", null)
                }
                return true
            }
        }

    // ── ActivityAware ────────────────────────────────────────────────────

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        Log.d(TAG, "onAttachedToActivity: ${binding.activity.javaClass.simpleName}")
        activity = binding.activity
        binding.addActivityResultListener(activityResultListener)
        syncStatusToFlutter()
    }

    /** Pushes the live tunnel state to Flutter when the app returns to foreground. */
    private fun syncStatusToFlutter() {
        val liveStatus = resolveLiveStatus()
        if (liveStatus != currentStatus) {
            Log.i(TAG, "syncStatusToFlutter: $currentStatus → $liveStatus")
            emitStatusToFlutter(liveStatus)
        }
    }

    override fun onDetachedFromActivityForConfigChanges() {
        Log.d(TAG, "onDetachedFromActivityForConfigChanges")
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        Log.d(TAG, "onReattachedToActivityForConfigChanges")
        activity = binding.activity
        binding.addActivityResultListener(activityResultListener)
        syncStatusToFlutter()
    }

    override fun onDetachedFromActivity() {
        Log.d(TAG, "onDetachedFromActivity")
        activity = null
    }
}
