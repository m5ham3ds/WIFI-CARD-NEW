package com.m5ham3d.wificard.engine

import java.net.URI

/**
 * Matches the legacy policy: allow certificate exceptions only for a configured
 * router host or a private/local router endpoint; never trust an external host.
 */
internal object LegacyRouterHostPolicy {
    fun isPrivateNetworkOrRouterHost(
        hostOrUrl: String,
        targetRouterIp: String? = null
    ): Boolean {
        val host = try {
            if (hostOrUrl.contains("://")) {
                URI(hostOrUrl).host ?: hostOrUrl
            } else {
                hostOrUrl.substringBefore(":").substringBefore("/")
            }
        } catch (_: Exception) {
            hostOrUrl.substringBefore(":").substringBefore("/")
        }.trim().lowercase()

        if (host.isEmpty()) return false
        if (!targetRouterIp.isNullOrBlank() && host == targetRouterIp.trim().lowercase()) {
            return true
        }
        if (host == "localhost" || host == "127.0.0.1" || host == "::1") return true
        if (host.endsWith(".local") || host.endsWith(".lan") || host.endsWith(".home")) return true

        val routerHosts = setOf(
            "routerlogin.net",
            "routerlogin.com",
            "tplinkwifi.net",
            "tplinkrepeater.net",
            "router.asus.com",
            "tendawifi.com",
            "fritz.box",
            "my.router",
            "wifi.sd.net",
            "abasha.com",
            "www.abasha.com",
            "bello.com",
            "www.bello.com",
            "r.com"
        )
        if (host in routerHosts) return true

        val parts = host.split(".")
        if (parts.size == 4) {
            val octets = parts.mapNotNull { it.toIntOrNull() }
            if (octets.size == 4 && octets.all { it in 0..255 }) {
                val first = octets[0]
                val second = octets[1]
                return when {
                    first == 10 -> true
                    first == 172 && second in 16..31 -> true
                    first == 192 && second == 168 -> true
                    first == 127 -> true
                    first == 169 && second == 254 -> true
                    else -> false
                }
            }
        }
        return false
    }
}
