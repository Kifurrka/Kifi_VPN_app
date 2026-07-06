package com.vpnapp

import android.content.Context
import android.net.ConnectivityManager
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

object VkTurnProxyNative {
    @Volatile
    private var statusListener: (() -> Unit)? = null

    private val vpnReady = AtomicBoolean(false)
    private val vpnReadyLatch =
        AtomicReference(CountDownLatch(1))

    init {
        System.loadLibrary("vkturnproxy")
    }

    fun setStatusListener(listener: (() -> Unit)?) {
        statusListener = listener
    }

    @JvmStatic
    fun onNativeStatusChanged() {
        statusListener?.invoke()
    }

    fun activeNetworkHandle(context: Context): Long {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return 0L
        return cm.activeNetwork?.networkHandle ?: 0L
    }

    /** Called from [SingBoxVpnService] after [nativeSetVpnService]. */
    fun markVpnServiceReady() {
        vpnReady.set(true)
        vpnReadyLatch.get().countDown()
    }

    fun resetVpnServiceReady() {
        vpnReady.set(false)
        vpnReadyLatch.set(CountDownLatch(1))
    }

    fun waitForVpnServiceRegistered(timeoutMs: Long): Boolean {
        if (vpnReady.get() && SingBoxVpnService.runningInstance != null) {
            return true
        }
        return try {
            vpnReadyLatch.get().await(timeoutMs, TimeUnit.MILLISECONDS)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            false
        }
    }

    external fun nativeInitAndroid(context: Context, networkHandle: Long)

    external fun nativeSetVpnService(vpnService: android.net.VpnService, networkHandle: Long)

    external fun nativeStart(
        vkLink: String,
        peerAddr: String,
        sessionIdHex: String,
        listenAddr: String,
        turnHost: String,
        turnPort: String,
        streamCount: Int,
        useWb: Boolean,
        useUdp: Boolean,
        noDtls: Boolean,
        v1: Boolean,
        manualCaptcha: Boolean,
        debug: Boolean,
        networkHandle: Long,
    )

    external fun nativeStop()

    external fun nativeNotifyNetworkChange()

    external fun nativeGetStatusJson(): String

    external fun nativeSubmitCaptchaToken(token: String): Boolean
}
