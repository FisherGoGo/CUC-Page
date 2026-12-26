package cn.cuchelper.cuc_helper

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Dialog
import android.graphics.Bitmap
import android.graphics.Color
import android.net.http.SslError
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebViewDatabase
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.plugin.common.MethodChannel

/** A single app-private WebView handles both user interaction and read-only requests. */
internal class CampusBrowser(private val activity: Activity) {
    private var web: WebView? = null
    private var dialog: Dialog? = null
    private var hostLabel: TextView? = null
    private var ready = false
    private var cancelled = false
    private var failed = false
    private val pending = mutableSetOf<MethodChannel.Result>()

    fun state(): Map<String, Any> {
        val origin = CampusSites.origin(web?.url)
        return mapOf(
            "origin" to (origin ?: ""),
            "ready" to (origin != null && ready && !failed && !cancelled),
            "cancelled" to cancelled,
            "failed" to failed
        )
    }

    fun navigate(url: String, visible: Boolean) {
        require(CampusSites.origin(url) != null)
        val view = web ?: create()
        interrupt()
        view.stopLoading()
        ready = false
        failed = false
        cancelled = false
        hostLabel?.text = "正在连接学校…"
        show(visible)
        view.loadUrl(url)
    }

    fun show(visible: Boolean) {
        if (visible && !cancelled && !activity.isFinishing) dialog?.show() else dialog?.hide()
    }

    fun evaluate(origin: String, script: String, result: MethodChannel.Result) {
        val view = web
        if (view == null || !ready || failed || cancelled || !CampusSites.readerAllowed(view.url, origin)) {
            result.error("wrong_origin", null, null)
            return
        }
        // Check the main frame again inside the renderer in case navigation overtakes this call.
        val expression = "(()=>location.origin==='$origin'?($script\n):null)()"
        pending.add(result)
        try {
            view.evaluateJavascript(expression) { json ->
                if (!pending.remove(result)) return@evaluateJavascript
                if (web === view && ready && CampusSites.readerAllowed(view.url, origin)) {
                    result.success(json ?: "null")
                } else {
                    result.error("wrong_origin", null, null)
                }
            }
        } catch (e: Exception) {
            pending.remove(result)
            throw e
        }
    }

    private fun interrupt() {
        for (result in pending) result.error("cancelled", null, null)
        pending.clear()
    }

    private fun fail() {
        ready = false
        failed = true
        interrupt()
        hostLabel?.text = "暂时无法访问学校网站"
    }

    @SuppressLint("SetJavaScriptEnabled")
    @Suppress("DEPRECATION")
    private fun create(): WebView {
        WebView.setWebContentsDebuggingEnabled(false)
        val view = WebView(activity)
        web = view
        with(view.settings) {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSavePassword(false)
            saveFormData = false
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(true) // WebChromeClient denies creation instead of replacing this tab.
            builtInZoomControls = true
            displayZoomControls = false
            useWideViewPort = true
            loadWithOverviewMode = true
            setGeolocationEnabled(false)
            cacheMode = WebSettings.LOAD_NO_CACHE
        }
        if (Build.VERSION.SDK_INT >= 26) {
            view.importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        }
        CookieManager.getInstance().setAcceptThirdPartyCookies(view, false)
        view.setDownloadListener { _, _, _, _, _ -> fail() }
        view.webChromeClient = WebChromeClient()
        view.webViewClient = Client()
        dialog = loginDialog(view)
        return view
    }

    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            if (!request.isForMainFrame) return request.url.scheme !in setOf("https", "about")
            if (CampusSites.origin(request.url.toString()) != null) return false
            if (web === view) fail()
            return true
        }

        // shouldOverrideUrlLoading does not cover form POSTs.
        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
            if (!request.isForMainFrame || CampusSites.origin(request.url.toString()) != null) return null
            return WebResourceResponse("text/plain", "utf-8", 403, "Blocked", emptyMap(), null)
        }

        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            if (web !== view || cancelled) return
            val origin = CampusSites.origin(url)
            if (origin == null) {
                view.stopLoading()
                fail()
                return
            }
            interrupt()
            ready = false
            failed = false
            hostLabel?.text = origin.removePrefix("https://")
        }

        override fun onPageFinished(view: WebView, url: String) {
            if (web !== view || failed || cancelled) return
            val origin = CampusSites.origin(url) ?: return
            if (origin != CampusSites.origin(view.url)) return
            ready = true
            hostLabel?.text = origin.removePrefix("https://")
            CookieManager.getInstance().flush()
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (web === view && request.isForMainFrame && !cancelled) fail()
        }

        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
            if (web === view && request.isForMainFrame && !cancelled) fail()
        }

        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            handler.cancel()
            if (web === view && error.url == view.url && !cancelled) fail()
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            if (web === view) {
                fail()
                dispose()
            }
            return true
        }
    }

    @Suppress("DEPRECATION")
    private fun loginDialog(view: WebView): Dialog {
        val root = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.WHITE)
        }
        val header = LinearLayout(activity).apply { gravity = Gravity.CENTER_VERTICAL }
        val inset = (16 * activity.resources.displayMetrics.density).toInt()
        hostLabel = TextView(activity).apply {
            setTextColor(Color.rgb(31, 48, 65))
            textSize = 15f
            setPadding(inset, 0, 0, 0)
            text = "中国传媒大学统一认证"
            header.addView(this, LinearLayout.LayoutParams(0, -2, 1f))
        }
        val popup = Dialog(activity, android.R.style.Theme_Material_Light_NoActionBar)
        header.addView(Button(activity, null, android.R.attr.borderlessButtonStyle).apply {
            text = "关闭"
            setTextColor(Color.rgb(29, 83, 152))
            setOnClickListener { popup.cancel() }
        })
        root.addView(header, -1, -2)
        root.addView(view, LinearLayout.LayoutParams(-1, 0, 1f))
        popup.window?.apply {
            addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            if (Build.VERSION.SDK_INT >= 30) {
                setDecorFitsSystemWindows(false)
                root.setOnApplyWindowInsetsListener { _, insets ->
                    val bars = insets.getInsets(
                        WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout() or WindowInsets.Type.ime()
                    )
                    root.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                    WindowInsets.CONSUMED
                }
            }
        }
        popup.setContentView(root)
        popup.setCanceledOnTouchOutside(false)
        popup.setOnCancelListener {
            if (web === view) {
                cancelled = true
                ready = false
                interrupt()
                view.stopLoading()
            }
        }
        return popup
    }

    @Suppress("DEPRECATION")
    fun clear(done: (Boolean) -> Unit) {
        cancelled = true
        val view = web ?: create()
        view.stopLoading()
        view.clearHistory()
        view.clearFormData()
        view.clearSslPreferences()
        view.clearCache(true)
        dispose()
        WebViewDatabase.getInstance(activity).apply {
            clearHttpAuthUsernamePassword()
            clearFormData()
            clearUsernamePassword()
        }
        val storage = WebStorage.getInstance()
        storage.deleteAllData()
        // Queue the cookie purge after the WebStorage tasks, and acknowledge only after its callback.
        storage.getOrigins {
            val cookies = CookieManager.getInstance()
            cookies.removeAllCookies {
                done(runCatching { cookies.flush(); !cookies.hasCookies() }.getOrDefault(false))
            }
        }
    }

    fun dispose() {
        interrupt()
        ready = false
        val view = web
        web = null
        dialog?.dismiss()
        dialog = null
        hostLabel = null
        (view?.parent as? ViewGroup)?.removeView(view)
        view?.destroy()
    }
}
