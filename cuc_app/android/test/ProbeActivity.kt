package cn.cuchelper.cuc_helper

import android.app.Activity
import android.os.Bundle
import android.util.Log
import android.webkit.*
import android.graphics.Bitmap
import androidx.webkit.CookieManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import java.lang.reflect.Proxy
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Only bundled in the separate, offline test APK. Never run against the production profile. */
class ProbeActivity : Activity() {
    private val acad = "https://bkjw.cuc.edu.cn/dtjwapp/sys/wdkb/*default/index.do"
    private val sso = "https://sso.cuc.edu.cn/authserver/login"
    private val lms = "https://courses.cuc.edu.cn/user/index"
    private val data = "mock-only-data-123"
    private val fixture = "mock-only-session-abc"
    private val cookieManager get() = CookieManager.getInstance()
    private val marker get() = File(noBackupFilesDir, "campus.logout")
    private val sessionFile get() = File(noBackupFilesDir, "campus.session.v1")
    private fun report(value: String) { Log.i("CucSessionSmoke", "$packageName $value") }
    private lateinit var channel: CampusChannel
    private val method = CampusChannel::class.java.getDeclaredMethod("handle", MethodCall::class.java, MethodChannel.Result::class.java).apply { isAccessible = true }

    private fun call(name: String, params: Map<String, Any> = emptyMap()): Any? {
        val wait = CountDownLatch(1)
        var v: Any? = null
        runOnUiThread {
            method.invoke(channel, MethodCall(name, params), object : MethodChannel.Result {
                override fun success(result: Any?) { v = result; wait.countDown() }
                override fun error(code: String, m: String?, d: Any?) { v = "ERR-"+code; wait.countDown() }
                override fun notImplemented() { v = "UNKNOWN"; wait.countDown() }
            })
        }
        check(wait.await(20, TimeUnit.SECONDS))
        return v
    }

    // Reuse the production navigation checks, but serve all pages from memory.
    private fun bindInterception() {
        val wait = CountDownLatch(1)
        runOnUiThread {
            val browser = CampusChannel::class.java.getDeclaredField("browser").apply { isAccessible = true }.get(channel) as CampusBrowser
            val view = CampusBrowser::class.java.getDeclaredMethod("create").apply { isAccessible = true }.invoke(browser) as WebView
            view.settings.blockNetworkLoads = true
            val delegate = view.webViewClient
            view.webViewClient = object : WebViewClient() {
                override fun onPageStarted(v: WebView, u: String, b: Bitmap?) { delegate.onPageStarted(v, u, b) }
                override fun onPageFinished(v: WebView, u: String) { delegate.onPageFinished(v, u) }
                override fun shouldInterceptRequest(v: WebView, r: WebResourceRequest): WebResourceResponse {
                    return delegate.shouldInterceptRequest(v, r) ?: WebResourceResponse("text/html", "utf-8", "<!doctype html><meta charset=utf-8><title>demo</title>".byteInputStream())
                }
            }
            wait.countDown()
        }
        check(wait.await(20, TimeUnit.SECONDS))
    }

    private fun nav(url: String) {
        check(call("navigate", mapOf("url" to url, "visible" to false)) == null)
        repeat(30) {
            val state = call("state") as Map<*, *>
            if (state["ready"] == true) return
            Thread.sleep(250)
        }
        error("no-page")
    }

    private fun info(url: String) = CookieManagerCompat.getCookieInfo(cookieManager, url)
    private fun set(url: String, pair: String, opts: String) {
        cookieManager.setCookie(url, pair+"; Secure; HttpOnly; "+opts)
    }

    // All values are synthetic. Cookies must never leave the isolated test profile.
    private fun prepare() {
        set(sso, "TGC=$fixture", "Path=/authserver; SameSite=None")
        set(acad, "JSESSIONID=$fixture", "Path=/dtjwapp; SameSite=Lax")
        set(acad, "_WEU=$fixture", "Path=/; SameSite=Strict")
        set(lms, "__Host-session=$fixture", "Path=/; SameSite=Strict")
        set(lms, "__Secure-lms_session=$fixture", "Path=/user; Domain=courses.cuc.edu.cn; SameSite=None")
        set(lms, "SESSIONID=$fixture", "Path=/; Max-Age=7200")
        set(lms, "SID=not-stored", "Path=/; Partitioned; SameSite=None")
        set(acad, "unrelated=not-stored", "Path=/")
        set(acad, "SESSION=not-stored", "Path=/other")
        set(acad, "sid=not-stored", "Path=/; Domain=.cuc.edu.cn")
        set("https://open.weixin.qq.com/", "session=not-stored", "Path=/")
        val excluded = listOf(
            "password", "ticket", "route", "stat_session", "qr_session",
            "wx_ticket", "oauth_session", "csrf_session", "analytics_session"
        )
        for (name in excluded) set(sso, "$name=not-stored", "Path=/")
    }

    private fun clean() {
        val wait = CountDownLatch(1)
        runOnUiThread { cookieManager.removeAllCookies { wait.countDown() } }
        check(wait.await(10, TimeUnit.SECONDS))
    }

    private fun saveAndDropNativeSessions() {
        check(call("clear") == null)
        for (invalid in listOf("", "0", "03", "1/2", "1?x", "4".repeat(21))) {
            val course = mapOf("courseId" to invalid, "activityId" to "2")
            val activity = mapOf("courseId" to "1", "activityId" to invalid)
            check(call("openActivity", course) == "ERR-invalid_argument")
            check(call("openActivity", activity) == "ERR-invalid_argument")
        }
        for (invalid in listOf("", "1/2", "1?x", "4".repeat(21))) {
            check(call("openService", mapOf("service" to "labs", "labId" to invalid)) == "ERR-invalid_argument")
        }
        check(call("openService", mapOf("service" to "card", "labId" to "12")) == "ERR-invalid_argument")
        check(call("openService", mapOf("service" to "unknown")) == "ERR-invalid_argument")
        check(call("restoreSession") == "empty")
        bindInterception()
        prepare()
        nav(acad)
        check(call("saveSession", mapOf("site" to "lms")) == "unavailable")
        check(call("saveSession", mapOf("site" to "academic")) == "saved")
        check(call("saveSession", mapOf("site" to "academic")) == "saved")
        nav(lms)
        check(call("saveSession", mapOf("site" to "lms")) == "saved")
        val entries = org.json.JSONArray(CampusCache(this, CampusCache.Scope.SESSION).read())
        check(entries.length() == 5)
        check(!entries.toString().contains("not-stored"))
        check(!entries.toString().contains("expires="))
        check(!sessionFile.readBytes().toString(Charsets.UTF_8).contains(fixture))
        check(call("writeCache", mapOf("value" to data)) == null)
        check(call("readCache") == data)
        val released = CountDownLatch(1)
        runOnUiThread { cookieManager.removeSessionCookies { released.countDown() } }
        check(released.await(8, TimeUnit.SECONDS))
        cookieManager.flush()
        check(!info(acad).any { it.startsWith("JSESSIONID=") })
        check(info(lms).any { it.startsWith("SESSIONID=") && it.contains("expires=") })
        report("PASS-1 saved five selected headers and then purged temporary native cookies")
    }

    private fun restoreAfterRestart() {
        check(info(acad).isEmpty() && info(sso).isEmpty())
        check(info(lms).isNotEmpty() && info(lms).all { it.contains("expires=") })
        report("PASS-2 temporary native cookies absent before restore")
        check(call("restoreSession") == "restored")
        check(info(acad).any { it.startsWith("JSESSIONID=$fixture;") && it.contains("domain=bkjw.cuc.edu.cn; path=/dtjwapp; secure; httponly; samesite=lax") })
        check(info(acad).any { it.startsWith("_WEU=$fixture;") && it.contains("samesite=strict") })
        check(info(sso).any { it.startsWith("TGC=$fixture;") && it.contains("path=/authserver; secure; httponly; samesite=none") })
        check(info(lms).any { it.startsWith("__Host-session=$fixture;") && it.contains("domain=courses.cuc.edu.cn; path=/; secure; httponly; samesite=strict") })
        check(info(lms).any { it.startsWith("__Secure-lms_session=$fixture;") && it.contains("domain=.courses.cuc.edu.cn; path=/user; secure; httponly; samesite=none") })
        check(!info("https://sub.bkjw.cuc.edu.cn/dtjwapp/").any { it.startsWith("JSESSIONID=") })
        check(!info("https://bkjw.cuc.edu.cn/").any { it.startsWith("JSESSIONID=") })
        check(call("readCache") == data)
        report("PASS-2 cross process restore verified domain path HttpOnly Secure SameSite and prefixes")
        check(marker.createNewFile())
    }

    private fun logoutAndExpiry() {
        check(call("restoreSession") == "ERR-clear_pending")
        check(call("readCache") == "ERR-clear_pending")
        check(call("navigate", mapOf("url" to acad, "visible" to false)) == "ERR-clear_pending")
        check(call("clear") == null)
        check(!marker.exists() && !sessionFile.exists())
        check(!cookieManager.hasCookies())
        check(call("readCache") == null && call("restoreSession") == "empty")
        report("PASS-3 pending logout blocks access and can be retried")
        prepare()
        var clock = System.currentTimeMillis()
        val test = CampusSession(this) { clock }
        val day = 24L * 60 * 60 * 1000
        check(test.save("academic") == "saved")
        check(test.save("lms") == "saved")
        clock += day * 6
        check(test.save("lms") == "saved")
        clean()
        clock += day
        check(test.restore() == "restored")
        check(info(acad).isEmpty())
        check(info(lms).isNotEmpty())
        clean()
        clock += day * 6
        check(test.restore() == "empty")
        check(!sessionFile.exists())
        report("PASS-3 independent seven-day expiry from last successful update")
        prepare()
        check(test.save("academic") == "saved")
        clean()
        set(acad, "JSESSIONID=newer", "Path=/dtjwapp; Max-Age=3600")
        check(test.restore() == "restored")
        check(info(acad).any { it.startsWith("JSESSIONID=newer;") && it.contains("expires=") })
        check(!info(acad).any { it.startsWith("JSESSIONID=$fixture;") })
        report("PASS-3 no persistent overwrite")
        check(call("clear") == null)
        prepare()
        check(CampusSession(this).save("academic") == "saved")
        clean()
        val work = CountDownLatch(2)
        runOnUiThread {
            for ((name, params) in listOf("writeCache" to mapOf("value" to "X".repeat(900000)), "restoreSession" to emptyMap<String, String>())) {
                method.invoke(channel, MethodCall(name, params), object : MethodChannel.Result {
                    override fun success(result: Any?) { work.countDown() }
                    override fun error(code: String, m: String?, d: Any?) { work.countDown() }
                    override fun notImplemented() { }
                })
            }
        }
        check(call("clear") == null)
        check(work.await(10, TimeUnit.SECONDS))
        check(!cookieManager.hasCookies())
        check(!sessionFile.exists())
        report("PASS-3 queued write and restore cannot survive logout")
    }

    private fun verifyEmptyAfterRestart() {
        check(call("readCache") == null && call("restoreSession") == "empty")
        check(!cookieManager.hasCookies())
        report("PASS-4 final process has no auth or cache")
    }

    private fun execute(phase: Int) {
        when (phase) {
            1 -> saveAndDropNativeSessions()
            2 -> restoreAfterRestart()
            3 -> logoutAndExpiry()
            4 -> verifyEmptyAfterRestart()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        check(packageName.startsWith("cn.cuchelper.sessioncheck."))
        check(checkSelfPermission(android.Manifest.permission.INTERNET) == android.content.pm.PackageManager.PERMISSION_DENIED)
        val messenger = Proxy.newProxyInstance(
            javaClass.classLoader, arrayOf(BinaryMessenger::class.java)
        ) { _, _, _ -> null } as BinaryMessenger
        channel = CampusChannel(this, messenger)
        val phase = intent.getIntExtra("phase", 0)
        Thread {
            try {
                check(phase in 1..4)
                execute(phase)
                report("DONE-$phase pid=" + android.os.Process.myPid())
            } catch (e: Throwable) {
                report("FAIL-$phase " + e.javaClass.name + " " + e.stackTrace.firstOrNull())
            }
            runOnUiThread { channel.dispose(); finish() }
        }.start()
    }
}
