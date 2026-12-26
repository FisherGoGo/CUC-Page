package cn.cuchelper.cuc_helper

import java.net.URI

/** Only a business page can run a reader. Identity providers are navigation-only. */
internal object CampusSites {
    private val weChat = setOf(
        "open.weixin.qq.com", "login.weixin.qq.com", "mp.weixin.qq.com",
        "open.work.weixin.qq.com", "login.work.weixin.qq.com"
    )

    fun origin(url: String?): String? {
        if (url.isNullOrBlank()) return null
        // Parse just the authority. Some campus URLs contain unescaped path or fragment characters.
        val authority = url.substringBefore('?').substringBefore('#')
            .substringAfter("https://", "").substringBefore('/')
        if (!url.startsWith("https://") || authority.isEmpty()) return null
        val uri = try { URI("https://$authority") } catch (_: Exception) { return null }
        val host = uri.host?.lowercase() ?: return null
        if (uri.rawUserInfo != null || uri.port !in setOf(-1, 443)) return null
        if (authority.lowercase() !in setOf(host, "$host:443")) return null
        if (host != "cuc.edu.cn" && !host.endsWith(".cuc.edu.cn") && host !in weChat) return null
        return "https://$host"
    }

    fun readerAllowed(url: String?, expected: String): Boolean =
        expected in CampusEndpoint.readers && origin(url) == expected
}
