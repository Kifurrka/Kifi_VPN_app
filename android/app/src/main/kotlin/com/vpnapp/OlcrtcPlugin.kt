package com.vpnapp

import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel bridge for the olcRTC native socket protector.
 *
 * The engine lifecycle runs from Dart over FFI; this plugin only installs the
 * JNI protector against the running [SingBoxVpnService] so the engine's
 * WebRTC/ICE sockets bypass the VPN tunnel.
 */
class OlcrtcPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "installProtector" -> {
                val service = SingBoxVpnService.runningInstance
                if (service == null) {
                    Log.w(TAG, "installProtector: no VpnService running")
                    result.success(false)
                    return
                }
                try {
                    OlcrtcNative.installProtector(service)
                    result.success(true)
                } catch (e: Throwable) {
                    Log.e(TAG, "installProtector failed", e)
                    result.error("install_failed", e.message, null)
                }
            }

            "clearProtector" -> {
                try {
                    OlcrtcNative.clearProtector()
                } catch (e: Throwable) {
                    Log.w(TAG, "clearProtector error", e)
                }
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    companion object {
        private const val CHANNEL = "olcrtc/native"
        private const val TAG = "OlcrtcPlugin"
    }
}
