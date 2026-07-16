package com.vpnapp

import android.app.Activity
import android.content.Context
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
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout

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
    private lateinit var notificationActionEventChannel: EventChannel
    private var installedAppsChannel: InstalledAppsChannel? = null

    private var statusEventSink: EventChannel.EventSink? = null
    private var trafficEventSink: EventChannel.EventSink? = null
    private var notificationActionSink: EventChannel.EventSink? = null
    /** Queued while Flutter has no EventChannel listener yet (cold start from notification). */
    @Volatile private var pendingNotificationAction: String? = null

    private var activity: Activity? = null
    private var appContext: Context? = null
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

        /** Notification "Connect" — handled in Flutter after cancelPing. */
        fun notifyConnectRequestedFromNotification() {
            instance?.emitNotificationAction("connect")
        }

        /** Notification "Disconnect" — stops VPN + VK TURN via Flutter. */
        fun notifyDisconnectRequestedFromNotification() {
            instance?.emitNotificationAction("disconnect")
        }
    }

    /** Reconciles cached status with the live tunnel state from the service. */
    private fun resolveLiveStatus(): String = when {
        SingBoxVpnService.isTunnelActive -> "connected"
        SingBoxVpnService.isStopInProgress() -> "disconnecting"
        currentStatus.startsWith("error") -> currentStatus
        else -> "disconnected"
    }

    private fun emitStatusToFlutter(status: String) {
        currentStatus = status
        val sink = statusEventSink ?: return
        mainHandler.post { sink.success(status) }
    }

    private fun emitNotificationAction(action: String) {
        val sink = notificationActionSink
        if (sink == null) {
            Log.w(TAG, "notification $action requested but no Flutter listener — queued")
            pendingNotificationAction = action
            return
        }
        pendingNotificationAction = null
        mainHandler.post { sink.success(action) }
    }

    // ── FlutterPlugin ────────────────────────────────────────────────────

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        Log.i(TAG, "=== SingBoxPlugin attached to engine ===")
        appContext = binding.applicationContext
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

        notificationActionEventChannel =
            EventChannel(messenger, "com.vpnapp/singbox/notification_action")
        notificationActionEventChannel.setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    Log.d(TAG, "NotificationAction EventChannel: onListen")
                    notificationActionSink = sink
                    val pending = pendingNotificationAction
                    if (pending != null && sink != null) {
                        pendingNotificationAction = null
                        Log.i(TAG, "Replaying queued notification action: $pending")
                        mainHandler.post { sink.success(pending) }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    Log.d(TAG, "NotificationAction EventChannel: onCancel")
                    notificationActionSink = null
                }
            },
        )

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
        notificationActionEventChannel.setStreamHandler(null)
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
                val serverName   = call.argument<String>("serverName") ?: ""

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
                VkTurnWgConfigLog.logFromSingBoxConfig(config, "startVpn")
                startVpn(config, allowedApps, disallowedApps, splitMode, serverName, result)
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
                VkTurnWgConfigLog.logFromSingBoxConfig(config, "reloadVpn")
                Log.i(TAG, "  reloadVpn: sending ACTION_RELOAD to service (${config.length} chars)")
                val ctx = activity
                if (ctx == null) {
                    result.error("NO_ACTIVITY", "Activity not available", null)
                    return
                }
                val deferred = CompletableDeferred<kotlin.Result<Unit>>()
                SingBoxVpnService.pendingReloadResult = deferred
                val serverName = call.argument<String>("serverName") ?: ""
                val intent = Intent(ctx, SingBoxVpnService::class.java).apply {
                    action = SingBoxVpnService.ACTION_RELOAD
                    putExtra(SingBoxVpnService.EXTRA_CONFIG, config)
                    putExtra(SingBoxVpnService.EXTRA_SERVER_NAME, serverName)
                }
                ctx.startService(intent)
                pluginScope.launch {
                    try {
                        withTimeout(30_000) {
                            val reloadResult = deferred.await()
                            reloadResult.fold(
                                onSuccess = {
                                    mainHandler.post { result.success(null) }
                                },
                                onFailure = { e ->
                                    mainHandler.post {
                                        result.error(
                                            "RELOAD_FAILED",
                                            e.message ?: "reloadVpn failed",
                                            null,
                                        )
                                    }
                                },
                            )
                        }
                    } catch (e: TimeoutCancellationException) {
                        mainHandler.post {
                            result.error("RELOAD_TIMEOUT", "reloadVpn timed out", null)
                        }
                    } finally {
                        if (SingBoxVpnService.pendingReloadResult === deferred) {
                            SingBoxVpnService.pendingReloadResult = null
                        }
                    }
                }
            }

            "getCoreLog" -> {
                val ctx = activity
                if (ctx == null) {
                    result.error("NO_ACTIVITY", "Activity not available", null)
                    return
                }
                pluginScope.launch(Dispatchers.IO) {
                    try {
                        val logFile = File(ctx.filesDir, "box.log")
                        if (!logFile.exists()) {
                            Log.d(TAG, "  getCoreLog: box.log not found")
                            mainHandler.post { result.success("") }
                            return@launch
                        }
                        val lines = logFile.readLines()
                        val tail = if (lines.size > 500) lines.takeLast(500) else lines
                        Log.d(TAG, "  getCoreLog: returning ${tail.size} lines")
                        mainHandler.post { result.success(tail.joinToString("\n")) }
                    } catch (e: Exception) {
                        Log.e(TAG, "getCoreLog failed: ${e.message}", e)
                        mainHandler.post {
                            result.error("LOG_READ_FAILED", e.message, null)
                        }
                    }
                }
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
                    try {
                        val ok = SingBoxEphemeralProxy.applyConfig(
                            context = ctx,
                            configJson = config,
                        )
                        mainHandler.post { result.success(ok) }
                    } catch (e: Exception) {
                        Log.e(TAG, "applyEphemeralProxy failed: ${e.message}", e)
                        mainHandler.post {
                            result.error("EPHEMERAL_APPLY_FAILED", e.message, null)
                        }
                    }
                }
            }

            "stopEphemeralProxy" -> {
                pluginScope.launch {
                    try {
                        SingBoxEphemeralProxy.stop()
                        mainHandler.post { result.success(null) }
                    } catch (e: Exception) {
                        Log.e(TAG, "stopEphemeralProxy failed: ${e.message}", e)
                        mainHandler.post {
                            result.error("EPHEMERAL_STOP_FAILED", e.message, null)
                        }
                    }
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

            "triggerUrlTest" -> {
                val groupTag = call.argument<String>("groupTag")
                if (groupTag == null) {
                    result.error("INVALID_ARG", "groupTag is required", null)
                    return
                }

                pluginScope.launch {
                    try {
                        SingBoxEphemeralProxy.triggerUrlTest(groupTag)
                        mainHandler.post { result.success(null) }
                    } catch (e: Exception) {
                        Log.e(TAG, "triggerUrlTest failed: ${e.message}", e)
                        mainHandler.post {
                            result.error("URLTEST_TRIGGER_FAILED", e.message, null)
                        }
                    }
                }
            }

            "pollUrlTestDelays" -> {
                val outboundTags = call.argument<List<String>>("outboundTags")
                if (outboundTags == null) {
                    result.error("INVALID_ARG", "outboundTags is required", null)
                    return
                }

                pluginScope.launch {
                    try {
                        val delays = SingBoxEphemeralProxy.pollUrlTestDelays(outboundTags)
                        mainHandler.post { result.success(delays) }
                    } catch (e: Exception) {
                        Log.e(TAG, "pollUrlTestDelays failed: ${e.message}", e)
                        mainHandler.post {
                            result.error("URLTEST_POLL_FAILED", e.message, null)
                        }
                    }
                }
            }

            "showReconnectNotification" -> {
                val ctx = appContext
                if (ctx == null) {
                    result.error("NO_CONTEXT", "Application context not available", null)
                    return
                }
                val reason = call.argument<String>("reason") ?: "connectivity_lost"
                VpnReconnectNotificationHelper.show(ctx, reason)
                result.success(null)
            }

            "dismissReconnectNotification" -> {
                val ctx = appContext
                if (ctx == null) {
                    result.error("NO_CONTEXT", "Application context not available", null)
                    return
                }
                VpnReconnectNotificationHelper.dismiss(ctx)
                result.success(null)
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
        serverName: String,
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
            pendingServerName   = serverName
            ctx.startActivityForResult(vpnIntent, VPN_PERMISSION_REQUEST_CODE)
            return
        }

        Log.i(TAG, "VPN permission already granted — launching service directly")
        launchVpnService(ctx, config, allowedApps, disallowedApps, splitMode, serverName)
        result.success(null)
    }

    private fun launchVpnService(
        ctx: Activity,
        config: String,
        allowedApps: List<String>?,
        disallowedApps: List<String>?,
        splitMode: String,
        serverName: String,
    ) {
        Log.i(TAG, "launchVpnService | splitMode=$splitMode | allowed=${allowedApps?.size ?: 0} | disallowed=${disallowedApps?.size ?: 0}")
        val intent = Intent(ctx, SingBoxVpnService::class.java).apply {
            action = SingBoxVpnService.ACTION_START
            putExtra(SingBoxVpnService.EXTRA_CONFIG, config)
            allowedApps?.let    { putExtra(SingBoxVpnService.EXTRA_ALLOWED_APPS, it.toTypedArray()) }
            disallowedApps?.let { putExtra(SingBoxVpnService.EXTRA_DISALLOWED_APPS, it.toTypedArray()) }
            putExtra(SingBoxVpnService.EXTRA_SPLIT_MODE, splitMode)
            putExtra(SingBoxVpnService.EXTRA_SERVER_NAME, serverName)
        }
        Log.d(TAG, "Starting foreground service...")
        ctx.startForegroundService(intent)
        Log.i(TAG, "startForegroundService() called ✓")
    }

    private fun stopVpn(result: Result) {
        val ctx = appContext ?: activity?.applicationContext
        if (ctx == null) {
            Log.e(TAG, "stopVpn: no application context")
            result.error("NO_CONTEXT", "Application context not available", null)
            return
        }
        // Soft disconnect — same path as the notification "Отключить" button.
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
    private var pendingServerName:    String = ""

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
                    launchVpnService(ctx, cfg, pendingAllowedApps, pendingDisallowedApps, pendingSplitMode, pendingServerName)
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
