package com.vpnapp

import android.util.Log
import com.vpnapp.BuildConfig
import org.json.JSONObject

/** Logs WireGuard fields from sing-box JSON for VK TURN debugging. */
object VkTurnWgConfigLog {
    private const val TAG = "VkTurnWgKeys"

    fun logFromSingBoxConfig(config: String, context: String) {
        if (!BuildConfig.DEBUG) return
        try {
            val root = JSONObject(config)
            val outbounds = root.optJSONArray("outbounds") ?: return
            for (i in 0 until outbounds.length()) {
                val outbound = outbounds.optJSONObject(i) ?: continue
                if (outbound.optString("type") != "wireguard") continue
                if (outbound.optString("tag") != "vk-turn-tunnel") continue
                logOutbound(outbound, context)
                return
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to parse sing-box config ($context): ${e.message}")
        }
    }

    private fun logOutbound(outbound: JSONObject, context: String) {
        val privateKey = outbound.optString("private_key")
        val peerPublicKey = outbound.optString("peer_public_key")
        val localAddress = outbound.optJSONArray("local_address")?.optString(0) ?: ""
        val server = outbound.optString("server")
        val serverPort = outbound.optInt("server_port", -1)
        val detour = outbound.optString("detour")

        val peers = outbound.optJSONArray("peers")
        val peerServer: String
        val peerPort: Int
        val peerPub: String
        if (peers != null && peers.length() > 0) {
            val peer = peers.getJSONObject(0)
            peerServer = peer.optString("server")
            peerPort = peer.optInt("server_port", -1)
            peerPub = peer.optString("public_key")
        } else {
            peerServer = server
            peerPort = serverPort
            peerPub = peerPublicKey
        }

        Log.i(
            TAG,
            "═══ VK-TURN WireGuard config ($context) ═══\n" +
                "  detour=$detour\n" +
                "  private_key=$privateKey\n" +
                "  peer_public_key=$peerPub\n" +
                "  local_address=$localAddress\n" +
                "  wg_peer_endpoint=$peerServer:$peerPort\n" +
                "  Compare with server: wg show wg-vk",
        )
    }
}
