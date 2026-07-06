package com.vpnapp

import android.content.Context
import android.net.Uri
import android.util.Log
import java.io.File
import java.net.BindException
import java.net.DatagramSocket
import java.net.InetSocketAddress

/**
 * Pre-flight UDP bind checks for VK TURN multi-tunnel ports (9000–9007).
 */
object VkTurnPortProbe {
    private const val TAG = "VkTurnPortProbe"

    /** Known conflict: wireguard-turn-android defaults to 127.0.0.1:9000. */
    const val WG_TURN_ANDROID_PACKAGE = "com.wgturn.android"

    data class PortConflict(
        val port: Int,
        val ownerPackages: List<String>,
    )

    /**
     * Returns the first port in [basePort, basePort+count) that cannot be bound,
     * plus package names that own the port per /proc/net/udp (if known).
     */
    fun findListenPoolConflict(
        context: Context,
        basePort: Int,
        count: Int,
    ): PortConflict? {
        for (i in 0 until count) {
            val port = basePort + i
            if (canBindUdp("127.0.0.1", port)) continue
            val owners = lookupUdpPortOwners(context, port)
            Log.w(TAG, "port $port busy owners=$owners")
            return PortConflict(port, owners)
        }
        return null
    }

    private fun canBindUdp(host: String, port: Int): Boolean {
        return try {
            DatagramSocket(null).use { socket ->
                socket.reuseAddress = true
                socket.bind(InetSocketAddress(host, port))
            }
            true
        } catch (_: BindException) {
            false
        } catch (e: Exception) {
            Log.w(TAG, "bind probe $host:$port: ${e.message}")
            false
        }
    }

    /** Parses /proc/net/udp; port field is little-endian hex (9000 → 2328). */
    internal fun lookupUdpPortOwners(context: Context, port: Int): List<String> {
        val portHex = String.format("%04X", port)
        val uids = mutableSetOf<Int>()
        try {
            File("/proc/net/udp").readLines().drop(1).forEach { line ->
                val parts = line.trim().split(Regex("\\s+"))
                if (parts.size < 8) return@forEach
                val local = parts[1].uppercase()
                if (!local.endsWith(":$portHex")) return@forEach
                parts[7].toIntOrNull()?.let { uids.add(it) }
            }
        } catch (e: Exception) {
            Log.w(TAG, "read /proc/net/udp: ${e.message}")
        }
        if (uids.isEmpty()) return listOf("another app")
        return uids.flatMap { uid ->
            context.packageManager.getPackagesForUid(uid)?.toList() ?: listOf("uid:$uid")
        }.distinct()
    }

    fun formatConflictError(conflict: PortConflict, basePort: Int, count: Int): String {
        val owners = conflict.ownerPackages.joinToString(", ")
        val range = if (count == 1) "$basePort" else "$basePort-${basePort + count - 1}"
        val hint = when {
            conflict.ownerPackages.any { it == WG_TURN_ANDROID_PACKAGE } ->
                "Остановите или удалите приложение WireGuard TURN ($WG_TURN_ANDROID_PACKAGE) — " +
                    "оно слушает 127.0.0.1:${conflict.port}."
            else ->
                "Остановите приложение, занимающее порт ${conflict.port} ($owners)."
        }
        return "Порты VK TURN ($range) недоступны: ${conflict.port} занят ($owners). $hint"
    }
}
