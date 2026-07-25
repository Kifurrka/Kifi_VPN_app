package com.vpnapp

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(SingBoxPlugin())
        // VkTurnProxyPlugin is disabled: it loads libvkturnproxy.so (a Go
        // c-shared runtime) at startup, which clashes with libolcrtc.so's Go
        // runtime and crashes ("unexpected signal during runtime execution").
        // olcRTC replaces the legacy VK WebRTC path; re-enable only if both are
        // ever merged into a single Go runtime.
        // flutterEngine.plugins.add(VkTurnProxyPlugin())
        flutterEngine.plugins.add(OlcrtcPlugin())
    }

    override fun onResume() {
        super.onResume()
        SingBoxPlugin.onAppResumed()
    }
}
