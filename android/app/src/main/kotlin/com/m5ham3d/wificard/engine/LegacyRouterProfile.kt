package com.m5ham3d.wificard.engine

/**
 * Session-only projection of the legacy RouterProfileEntity.
 *
 * The old entity fields are represented explicitly. The current Flutter app
 * supplies username/password from Android Secure Storage; this object is
 * short-lived and is never written back to SQLite.
 */
data class LegacyRouterProfile(
    val id: Long = 0L,
    val name: String,
    val ip: String,
    val protocol: String,
    val username: String,
    val password: String,
    val passwordEnabled: Boolean,
    val strategyId: String,
    val loginPath: String,
    val usernameSelector: String,
    val passwordSelector: String,
    val submitSelector: String,
    val logoutSelector: String,
    val successIndicator: String,
    val failureIndicator: String,
    val customJs: String?,
    val md5Salt: String,
    val authType: String,
    val isActive: Boolean,
    val isDefault: Boolean,
    val port: Int
) {
    fun getEffectivePassword(): String = if (passwordEnabled) password else ""

    fun getFullLoginUrl(): String {
        val cleanProtocol = protocol.trim().lowercase()
        val cleanHost = ip.trim()
        val cleanPath = loginPath.trim().let {
            if (it.startsWith("/")) it else "/$it"
        }
        val defaultPort = if (cleanProtocol == "https") 443 else 80
        val portPart = if (port == defaultPort) "" else ":$port"
        return "$cleanProtocol://$cleanHost$portPart$cleanPath"
    }
}
