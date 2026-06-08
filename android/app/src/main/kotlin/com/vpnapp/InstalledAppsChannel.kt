package com.vpnapp

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Exposes installed (user) apps — including their launcher icons — to Flutter
 * via MethodChannel. Replaces the discontinued `device_apps` pub package.
 *
 * Channel: "com.vpnapp/installed_apps"
 * Method:  "getInstalledApps" → List<Map<String, Any>>
 *          Each map: {"packageName": "...", "appName": "...", "icon": ByteArray (PNG)}
 */
class InstalledAppsChannel(private val binding: FlutterPlugin.FlutterPluginBinding) {

    companion object {
        const val CHANNEL = "com.vpnapp/installed_apps"
        private const val TAG = "InstalledAppsChannel"
        private const val ICON_SIZE_PX = 64
        private const val PNG_QUALITY = 80
    }

    private val channel = MethodChannel(binding.binaryMessenger, CHANNEL)
    private val executor = Executors.newSingleThreadExecutor()

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "getInstalledApps") {
                executor.execute {
                    try {
                        result.success(getInstalledApps())
                    } catch (e: Exception) {
                        Log.e(TAG, "getInstalledApps failed", e)
                        result.error("INSTALLED_APPS_ERROR", e.message, null)
                    }
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun getInstalledApps(): List<Map<String, Any>> {
        val pm = binding.applicationContext.packageManager
        val mainIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val selfPackage = binding.applicationContext.packageName

        @Suppress("DEPRECATION")
        val activities = pm.queryIntentActivities(mainIntent, 0)

        val seen = mutableSetOf<String>()

        return activities
            .mapNotNull { resolveInfo ->
                val packageName = resolveInfo.activityInfo.packageName
                if (packageName == selfPackage || !seen.add(packageName)) {
                    return@mapNotNull null
                }
                val appName = resolveInfo.loadLabel(pm).toString()
                val map = mutableMapOf<String, Any>(
                    "packageName" to packageName,
                    "appName" to appName,
                )
                drawableToPng(resolveInfo.loadIcon(pm))?.let { map["icon"] = it }
                map
            }
            .sortedBy { (it["appName"] as? String)?.lowercase() }
    }

    /** Renders a [Drawable] to a square PNG byte array, or null on failure. */
    private fun drawableToPng(drawable: Drawable?): ByteArray? {
        if (drawable == null) return null
        return try {
            val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, ICON_SIZE_PX, ICON_SIZE_PX, true)
            } else {
                val bmp = Bitmap.createBitmap(ICON_SIZE_PX, ICON_SIZE_PX, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                bmp
            }
            ByteArrayOutputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.PNG, PNG_QUALITY, stream)
                stream.toByteArray()
            }
        } catch (e: Exception) {
            Log.w(TAG, "drawableToPng failed: ${e.message}")
            null
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }
}
