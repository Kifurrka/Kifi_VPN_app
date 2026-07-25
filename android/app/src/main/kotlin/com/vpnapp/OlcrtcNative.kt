package com.vpnapp

import android.net.VpnService

/**
 * Thin JNI surface for the olcRTC engine's Android socket protector.
 *
 * The engine lifecycle (start/stop/config) is driven from Dart over FFI against
 * the same `libolcrtc.so`. The only piece that must go through the JVM is
 * protecting the engine's WebRTC/ICE sockets from the VPN tunnel, which needs
 * [VpnService.protect]. Install the protector from the running VpnService
 * before starting the engine, and clear it on teardown.
 */
object OlcrtcNative {
    @Volatile
    private var loaded = false

    @Synchronized
    private fun ensureLoaded() {
        if (loaded) return
        System.loadLibrary("olcrtc")
        loaded = true
    }

    /** Registers the protector, capturing [vpnService] for protect() calls. */
    fun installProtector(vpnService: VpnService) {
        ensureLoaded()
        nativeInstallProtector(vpnService)
    }

    /** Clears the protector and releases the VpnService reference. */
    fun clearProtector() {
        if (!loaded) return
        nativeClearProtector()
    }

    private external fun nativeInstallProtector(vpnService: VpnService)

    private external fun nativeClearProtector()
}
