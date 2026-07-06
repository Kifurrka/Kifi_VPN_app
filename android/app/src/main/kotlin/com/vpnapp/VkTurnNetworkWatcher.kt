package com.vpnapp

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Restarts VK TURN when the **default** physical network changes (Wi‑Fi ↔ LTE).
 */
object VkTurnNetworkWatcher {
    private const val TAG = "VkTurnNetworkWatcher"
    private const val MONITOR_DELAY_MS = 2000L
    private const val RESTART_DEBOUNCE_MS = 1500L

    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var registered = false

    @Volatile
    private var monitoringEnabled = false

    @Volatile
    private var lastNetworkHandle: Long = 0L

    @Volatile
    private var restartInFlight = false

    private var callback: ConnectivityManager.NetworkCallback? = null

    fun start(context: Context) {
        val app = context.applicationContext
        if (registered) return

        val cm = app.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return

        val networkCallback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                onDefaultNetworkChanged(app, network, "available")
            }
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                cm.registerDefaultNetworkCallback(networkCallback)
            } else {
                cm.registerNetworkCallback(
                    NetworkRequest.Builder()
                        .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                        .build(),
                    networkCallback,
                )
            }
            callback = networkCallback
            registered = true
            Log.i(TAG, "default network callback registered")
        } catch (e: Exception) {
            Log.e(TAG, "registerDefaultNetworkCallback failed: ${e.message}", e)
        }
    }

    fun stop(context: Context) {
        val cm = context.applicationContext
            .getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val cb = callback
        if (cm != null && cb != null) {
            try {
                cm.unregisterNetworkCallback(cb)
            } catch (e: Exception) {
                Log.w(TAG, "unregisterNetworkCallback: ${e.message}")
            }
        }
        callback = null
        registered = false
        monitoringEnabled = false
        lastNetworkHandle = 0L
        restartInFlight = false
    }

    /** Call after VPN + TURN are up; ignores the immediate VPN-induced network flap. */
    fun enableMonitoring(context: Context) {
        val app = context.applicationContext
        lastNetworkHandle = VkTurnProxyNative.activeNetworkHandle(app)
        monitoringEnabled = false
        mainHandler.postDelayed({
            monitoringEnabled = true
            lastNetworkHandle = VkTurnProxyNative.activeNetworkHandle(app)
            Log.i(TAG, "monitoring enabled, baseline handle=$lastNetworkHandle")
        }, MONITOR_DELAY_MS)
    }

    fun disableMonitoring() {
        monitoringEnabled = false
        lastNetworkHandle = 0L
    }

    private fun onDefaultNetworkChanged(context: Context, network: Network, reason: String) {
        if (!monitoringEnabled) return
        if (!SingBoxVpnService.isTunnelActive) return
        if (!VkTurnProxyPlugin.isTurnRunning) return

        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val handle = network.networkHandle
        if (handle == 0L || handle == lastNetworkHandle) return

        Log.i(TAG, "default network changed ($reason): $lastNetworkHandle → $handle")
        lastNetworkHandle = handle

        if (restartInFlight) return
        restartInFlight = true

        scope.launch {
            delay(RESTART_DEBOUNCE_MS)
            try {
                if (!SingBoxVpnService.isTunnelActive || !VkTurnProxyPlugin.isTurnRunning) {
                    return@launch
                }
                Log.i(TAG, "restarting VK TURN after default network change")
                VkTurnProxyPlugin.restartTurn(context.applicationContext, handle)
            } catch (e: Exception) {
                Log.e(TAG, "TURN restart after network change failed: ${e.message}", e)
            } finally {
                restartInFlight = false
            }
        }
    }
}
