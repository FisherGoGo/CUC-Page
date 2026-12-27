package cn.cuchelper.cuc_helper

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Lives for one Flutter engine. Never expose a JavaScript interface to the page. */
internal class CampusChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "cn.cuchelper/campus")
    private val browser = CampusBrowser(activity)
    private val cache = CampusCache(activity)
    private val session = CampusSession(activity)
    private val pendingClear = File(activity.noBackupFilesDir, "campus.logout")
    private var restoring = false
    private var started = false
    private var disposed = false

    // Activity recreation must not start a second worker while the old one drains.
    private companion object {
        val io = Executors.newSingleThreadExecutor()
        var clearing = false
        var generation = 0
    }

    init {
        channel.setMethodCallHandler(::handle)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (clearing || disposed) {
            result.error("busy", null, null)
            return
        }
        if (call.method != "clear" && pendingClear.exists()) {
            result.error("clear_pending", null, null)
            return
        }
        try {
            when (call.method) {
                "state" -> result.success(browser.state())
                "openService" -> {
                    val id = requireNotNull(call.argument<String>("service"))
                    val entry = requireNotNull(CampusEndpoint.services[id])
                    val lab = call.argument<String>("labId")
                    val target = if (lab == null) entry else {
                        require(id == "labs" && Regex("[0-9]{1,20}").matches(lab))
                        "https://lemdsys.cuc.edu.cn/App/model/LabOpen/Lab_detail.html?SYSBH=$lab&opentype=1"
                    }
                    activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(target)).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(null)
                }
                "openActivity" -> {
                    // Fixed LMS origin and route. The system browser does not
                    // receive any WebView cookies or signed attachment URLs.
                    val number = Regex("[1-9][0-9]{0,19}")
                    val course = requireNotNull(call.argument<String>("courseId"))
                    val item = requireNotNull(call.argument<String>("activityId"))
                    require(number.matches(course) && number.matches(item))
                    val url = Uri.parse("${CampusEndpoint.LMS.origin}/course/$course/learning-activity#/$item")
                    activity.startActivity(Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(null)
                }
                "navigate" -> {
                    if (restoring) {
                        result.error("busy", null, null)
                        return
                    }
                    started = true
                    browser.navigate(requireNotNull(call.argument("url")), call.argument<Boolean>("visible") == true)
                    result.success(null)
                }
                "show" -> {
                    browser.show(call.argument<Boolean>("visible") == true)
                    result.success(null)
                }
                "eval" -> browser.evaluate(
                    requireNotNull(call.argument("origin")), requireNotNull(call.argument("script")), result
                )
                "readCache" -> cacheTask(result) { cache.read() }
                "writeCache" -> {
                    val value = requireNotNull(call.argument<String>("value"))
                    cacheTask(result) { cache.write(value); null }
                }
                "restoreSession" -> {
                    if (started || restoring) {
                        result.success("unavailable")
                        return
                    }
                    restoring = true
                    sessionTask(result, restore = true) { session.restore() }
                }
                "saveSession" -> {
                    val site = requireNotNull(call.argument<String>("site"))
                    val state = browser.state()
                    val expected = CampusEndpoint.business(site)?.origin
                    if (expected == null || state["origin"] != expected || state["ready"] != true) {
                        result.success("unavailable")
                        return
                    }
                    sessionTask(result) { session.save(site) }
                }
                "clear" -> clear(result)
                else -> result.notImplemented()
            }
        } catch (_: IllegalArgumentException) {
            result.error("invalid_argument", null, null)
        } catch (_: Exception) {
            result.error("webview_failed", null, null)
        }
    }

    private fun sessionTask(result: MethodChannel.Result, restore: Boolean = false, task: () -> String) {
        val epoch = generation
        io.execute {
            val status = runCatching(task).getOrDefault("unavailable")
            activity.runOnUiThread {
                if (restore) restoring = false
                if (!disposed) result.success(if (epoch == generation) status else "unavailable")
            }
        }
    }

    private fun cacheTask(result: MethodChannel.Result, task: () -> String?) {
        val epoch = generation
        io.execute {
            val value = runCatching(task)
            activity.runOnUiThread {
                if (disposed) return@runOnUiThread
                when {
                    epoch != generation -> result.error("cancelled", null, null)
                    value.isFailure -> result.error("cache_failed", null, null)
                    else -> result.success(value.getOrNull())
                }
            }
        }
    }

    private fun clear(result: MethodChannel.Result) {
        clearing = true
        generation++
        started = false
        // A crash during logout leaves this marker in place. A later launch may only retry clear.
        val marked = runCatching {
            pendingClear.outputStream().use { it.fd.sync() }
        }.isSuccess
        browser.show(false)
        // Drain every older write and WebView restore before removing either the data or cookies.
        io.execute {
            val sessionOk = runCatching { session.clear() }.isSuccess
            val dataOk = runCatching { cache.clear() }.isSuccess
            activity.runOnUiThread {
                fun finish(browserOk: Boolean) {
                    val ok = marked && sessionOk && dataOk && browserOk && pendingClear.delete()
                    clearing = false
                    if (!disposed) {
                        if (ok) result.success(null) else result.error("clear_failed", null, null)
                    }
                }
                try { browser.clear(::finish) } catch (_: Exception) { finish(false) }
            }
        }
    }

    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        browser.dispose()
    }
}
