package com.vpnapp

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(SingBoxPlugin())
        flutterEngine.plugins.add(VkTurnProxyPlugin())
    }

    override fun onResume() {
        super.onResume()
        SingBoxPlugin.onAppResumed()
    }
}
