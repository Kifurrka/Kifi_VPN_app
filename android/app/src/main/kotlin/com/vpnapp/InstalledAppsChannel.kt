package com.vpnapp

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes installed (user) apps to Flutter via MethodChannel.
 * Replaces the discontinued `device_apps` pub package.
 *
 * Channel: "com.vpnapp/installed_apps"
 * Method:  "getInstalledApps" → List<Map<String, String>>
 *          Each map: {"packageName": "...", "appName": "..."}
 */
class InstalledAppsChannel(private val binding: FlutterPlugin.FlutterPluginBinding) {

    companion object {
        const val CHANNEL = "com.vpnapp/installed_apps"
    }

    private val channel = MethodChannel(binding.binaryMessenger, CHANNEL)

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "getInstalledApps") {
                result.success(getInstalledApps())
            } else {
                result.notImplemented()
            }
        }
    }

    private fun getInstalledApps(): List<Map<String, String>> {
        val pm = binding.applicationContext.packageManager
        val mainIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)

        @Suppress("DEPRECATION")
        val activities = pm.queryIntentActivities(mainIntent, 0)

        return activities
            .mapNotNull { resolveInfo ->
                val packageName = resolveInfo.activityInfo.packageName
                // Skip our own app
                if (packageName == binding.applicationContext.packageName) return@mapNotNull null
                val appName = resolveInfo.loadLabel(pm).toString()
                mapOf("packageName" to packageName, "appName" to appName)
            }
            .sortedBy { it["appName"] }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}
