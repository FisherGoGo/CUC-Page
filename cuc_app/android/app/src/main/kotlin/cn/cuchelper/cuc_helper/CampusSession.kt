package cn.cuchelper.cuc_helper

import android.content.Context
import android.webkit.CookieManager
import androidx.webkit.CookieManagerCompat
import androidx.webkit.WebViewFeature
import org.json.JSONArray
import org.json.JSONObject

/**
 * Only this application's WebView profile is involved. The MethodChannel receives a status,
 * never a cookie, a URL carrying a ticket, or an exception containing a request header.
 * Run on the same single worker as logout and the data cache.
 */
internal class CampusSession(context: Context, private val now: () -> Long = System::currentTimeMillis) {
    private val store = CampusCache(context, CampusCache.Scope.SESSION)

    private companion object {
        const val MAX_AGE = 7L * 24 * 60 * 60 * 1000
        val excluded = Regex("pass|pwd|ticket|qr|weixin|wechat|scan|route|affinity|stat|tracking|analytics|csrf|xsrf|captcha|oauth|nonce|remember|credential")
        val sessionNames = setOf("jsessionid", "session", "sessionid", "session_id", "_session_id")
        val privateSession = Regex("_?[a-z0-9]+[_-](?:session|sessionid|session_id|sid)")
    }

    private class Entry(val site: CampusEndpoint, val created: Long, val raw: String, val header: String) {
        val name = raw.substringBefore('=')
    }

    private fun allowedName(site: CampusEndpoint, name: String, httpOnly: Boolean): Boolean {
        val key = name.lowercase().removePrefix("__host-").removePrefix("__secure-")
        if (excluded.containsMatchIn(key)) return false
        if (key in sessionNames) return true
        if (site == CampusEndpoint.SSO && key in setOf("tgc", "castgc")) return true
        if (site == CampusEndpoint.ACADEMIC && key == "_weu") return true
        return httpOnly && (key == "sid" || privateSession.matches(key))
    }

    /** Reject unknown attributes, persistent/partitioned cookies and parent-domain cookies. */
    private fun parse(site: CampusEndpoint, timestamp: Long, raw: String): Entry? {
        if (raw.length !in 5..8192 || raw.any { it.code !in 32..126 }) return null
        val parts = raw.split(';')
        val pair = parts.first()
        val name = pair.substringBefore('=')
        if (pair.substringAfter('=', "").isEmpty()) return null
        val attrs = mutableMapOf<String, String?>()
        for (attr in parts.drop(1)) {
            val text = attr.trim()
            val key = text.substringBefore('=').lowercase()
            val value = if ('=' in text) text.substringAfter('=') else null
            if (key in attrs) return null
            when (key) {
                "secure", "httponly" -> if (value != null) return null
                "domain", "path" -> if (value.isNullOrEmpty()) return null
                "samesite" -> if (value?.lowercase() !in setOf("none", "lax", "strict")) return null
                else -> return null // Includes Expires and Max-Age. WebView alone owns those.
            }
            attrs[key] = value
        }
        if (!allowedName(site, name, "httponly" in attrs)) return null
        val domain = attrs["domain"]?.lowercase() ?: return null
        val path = attrs["path"] ?: return null
        if (domain != site.host && domain != ".${site.host}") return null
        if (!path.startsWith('/') || !(site.path == path ||
                site.path.startsWith(if (path.endsWith('/')) path else "$path/"))) return null
        if ("secure" !in attrs && attrs["samesite"].equals("none", true)) return null
        // Chromium reports a bare domain for host-only cookies. Explicitly setting Domain
        // on those would silently give subdomains access. Keep the leading dot only if present.
        val header = buildString {
            append(pair)
            append("; Path=").append(path)
            if (domain.startsWith('.')) append("; Domain=").append(domain)
            if ("secure" in attrs) append("; Secure")
            if ("httponly" in attrs) append("; HttpOnly")
            attrs["samesite"]?.let { append("; SameSite=").append(it) }
        }
        return Entry(site, timestamp, raw, header)
    }

    private fun load(at: Long): List<Entry> {
        val raw = store.read() ?: return emptyList()
        val rows = JSONArray(raw)
        val valid = buildList {
            for (i in 0 until rows.length()) {
                val row = rows.getJSONObject(i)
                val site = CampusEndpoint.valueOf(row.getString("site"))
                val created = row.getLong("created")
                if (created <= 0 || created > at || at - created >= MAX_AGE) continue
                parse(site, created, row.getString("cookie"))?.let { add(it) }
            }
        }
        if (valid.size != rows.length()) write(valid)
        return valid
    }

    private fun write(entries: List<Entry>) {
        if (entries.isEmpty()) {
            store.clear()
            return
        }
        val rows = JSONArray()
        for (entry in entries) {
            rows.put(JSONObject().put("site", entry.site.name).put("created", entry.created)
                .put("cookie", entry.raw))
        }
        store.write(rows.toString())
    }

    private fun headers(manager: CookieManager, site: CampusEndpoint): List<String> {
        val result = CookieManagerCompat.getCookieInfo(manager, site.url)
        // A provider that only supplies name=value cannot distinguish scope or persistence.
        check(result.all { raw ->
            val fields = raw.split(';').drop(1).map { it.trim().substringBefore('=').lowercase() }
            "domain" in fields && "path" in fields
        })
        return result
    }

    fun save(site: String): String {
        val current = CampusEndpoint.business(site) ?: return "unavailable"
        val at = now()
        val old = load(at)
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.GET_COOKIE_INFO)) return "unavailable"
        val manager = CookieManager.getInstance()
        val active = setOf(CampusEndpoint.SSO, current)
        val fresh = active.flatMap { host ->
            // Only a successful site checkpoint advances its own local retention time and SSO.
            headers(manager, host).mapNotNull { raw -> parse(host, at, raw) }
        }
        write(old.filterNot { it.site in active } + fresh)
        manager.flush()
        return if (fresh.isEmpty()) "empty" else "saved"
    }

    fun restore(): String {
        val entries = load(now())
        if (entries.isEmpty()) return "empty"
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.GET_COOKIE_INFO)) return "unavailable"
        val manager = CookieManager.getInstance()
        var restored = false
        val retained = mutableListOf<Entry>()
        for ((site, group) in entries.groupBy { it.site }) {
            val existing = headers(manager, site)
            val names = existing.mapTo(mutableSetOf()) { it.substringBefore('=') }
            for (entry in group) {
                // A newer WebView value (including a persistent one) always wins.
                if (entry.name !in names) manager.setCookie(site.url, entry.header)
            }
            val actual = headers(manager, site)
            for (entry in group) {
                if (entry.raw in actual) {
                    retained.add(entry)
                    restored = true
                }
            }
        }
        if (retained.size != entries.size) write(retained)
        return if (restored) "restored" else "empty"
    }

    fun clear() = store.clear()
}
