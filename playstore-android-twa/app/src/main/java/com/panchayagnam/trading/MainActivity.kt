package com.panchayagnam.trading

import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat

class MainActivity : AppCompatActivity() {

    private lateinit var webView: WebView
    private lateinit var progressBar: ProgressBar
    private lateinit var splashOverlay: LinearLayout
    private lateinit var errorOverlay: LinearLayout
    private var splashDismissed = false
    private val homeUrl = "https://panchayagnam.com/"

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Emerald Panchayagnam status & navigation bar styling + safe-area insets (prevents Android 15 edge-to-edge overlap)
        WindowCompat.setDecorFitsSystemWindows(window, true)
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
        window.statusBarColor = Color.parseColor("#022C22")
        window.navigationBarColor = Color.parseColor("#022C22")
        WindowCompat.getInsetsController(window, window.decorView)?.apply {
            isAppearanceLightStatusBars = false
            isAppearanceLightNavigationBars = false
        }

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#022C22"))
        }

        ViewCompat.setOnApplyWindowInsetsListener(root) { view, windowInsets ->
            val bars = windowInsets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout()
            )
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            windowInsets
        }

        webView = WebView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            setBackgroundColor(Color.parseColor("#022C22"))
        }

        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                10,
                Gravity.TOP
            )
            isIndeterminate = false
            max = 100
        }

        errorOverlay = LinearLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#022C22"))
            setPadding(48, 48, 48, 48)
            visibility = View.GONE

            addView(TextView(context).apply {
                text = "Panchayagnam"
                setTextColor(Color.parseColor("#34D399"))
                textSize = 22f
                gravity = Gravity.CENTER
            })
            addView(TextView(context).apply {
                text = "Unable to connect right now.\nCheck mobile internet & tap Retry."
                setTextColor(Color.WHITE)
                textSize = 15f
                gravity = Gravity.CENTER
                setPadding(0, 24, 0, 36)
            })
            addView(Button(context).apply {
                text = "Retry Connection"
                setBackgroundColor(Color.parseColor("#059669"))
                setTextColor(Color.WHITE)
                setOnClickListener {
                    errorOverlay.visibility = View.GONE
                    webView.visibility = View.VISIBLE
                    webView.loadUrl(webView.url ?: homeUrl)
                }
            })
        }

        val dp = resources.displayMetrics.density
        splashOverlay = LinearLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#022C22"))
            setPadding((32 * dp).toInt(), (32 * dp).toInt(), (32 * dp).toInt(), (32 * dp).toInt())

            val iconCard = FrameLayout(context).apply {
                layoutParams = LinearLayout.LayoutParams((108 * dp).toInt(), (108 * dp).toInt())
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 26 * dp
                    setColor(Color.parseColor("#064E3B"))
                    setStroke((2 * dp).toInt(), Color.parseColor("#34D399"))
                }
                val pad = (14 * dp).toInt()
                setPadding(pad, pad, pad, pad)
                addView(ImageView(context).apply {
                    setImageResource(R.mipmap.ic_launcher)
                    scaleType = ImageView.ScaleType.FIT_CENTER
                })
            }
            addView(iconCard)

            addView(TextView(context).apply {
                text = "PANCHAYAGNAM"
                setTextColor(Color.WHITE)
                textSize = 22f
                typeface = Typeface.DEFAULT_BOLD
                letterSpacing = 0.14f
                gravity = Gravity.CENTER
                setPadding(0, (22 * dp).toInt(), 0, (6 * dp).toInt())
            })

            addView(TextView(context).apply {
                text = "Multi-Broker Copy & Auto Trading"
                setTextColor(Color.parseColor("#A7F3D0"))
                textSize = 13f
                gravity = Gravity.CENTER
                setPadding(0, 0, 0, (28 * dp).toInt())
            })

            addView(ProgressBar(context).apply {
                layoutParams = LinearLayout.LayoutParams((32 * dp).toInt(), (32 * dp).toInt())
                isIndeterminate = true
            })
        }

        root.addView(webView)
        root.addView(progressBar)
        root.addView(splashOverlay)
        root.addView(errorOverlay)
        setContentView(root)

        configureWebView(webView)

        val rawInitialUrl = intent?.data?.toString()?.takeIf { it.startsWith("https://") } ?: homeUrl
        val separator = if (rawInitialUrl.contains("?")) "&" else "?"
        val initialUrl = "$rawInitialUrl${separator}app_v=${System.currentTimeMillis()}"
        webView.loadUrl(initialUrl)

        // Safety fallback so slow mobile networks never stay stuck on splash
        Handler(Looper.getMainLooper()).postDelayed({ dismissSplash() }, 4000L)

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (webView.canGoBack()) {
                    webView.goBack()
                } else {
                    finish()
                }
            }
        })
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun configureWebView(wv: WebView) {
        // Ensure latest mobile UI & fixes load immediately after deploys without stale disk cache
        wv.clearCache(true)
        val cookieManager = CookieManager.getInstance()
        cookieManager.setAcceptCookie(true)
        cookieManager.setAcceptThirdPartyCookies(wv, true)

        wv.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            javaScriptCanOpenWindowsAutomatically = true
            setSupportMultipleWindows(true)
            loadWithOverviewMode = true
            useWideViewPort = true
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            cacheMode = WebSettings.LOAD_NO_CACHE
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                safeBrowsingEnabled = true
            }
        }

        wv.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                progressBar.progress = newProgress
                progressBar.visibility = if (newProgress in 1..99) View.VISIBLE else View.GONE
            }

            override fun onCreateWindow(
                view: WebView?,
                isDialog: Boolean,
                isUserGesture: Boolean,
                resultMsg: Message?
            ): Boolean {
                // Route Razorpay / Broker OAuth popups seamlessly
                val transport = resultMsg?.obj as? WebView.WebViewTransport ?: return false
                val popupView = WebView(this@MainActivity).apply {
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                            val url = request?.url?.toString() ?: return false
                            if (!handleExternalOrPaymentUrl(url)) {
                                webView.loadUrl(url)
                            }
                            return true
                        }
                    }
                }
                transport.webView = popupView
                resultMsg.sendToTarget()
                return true
            }
        }

        wv.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                val url = request?.url?.toString() ?: return false
                return handleExternalOrPaymentUrl(url)
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                progressBar.visibility = View.GONE
                dismissSplash()
                super.onPageFinished(view, url)
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?
            ) {
                if (request?.isForMainFrame == true) {
                    dismissSplash()
                    webView.visibility = View.GONE
                    errorOverlay.visibility = View.VISIBLE
                }
            }
        }
    }

    private fun dismissSplash() {
        if (splashDismissed) return
        splashDismissed = true
        splashOverlay.animate()
            .alpha(0f)
            .setDuration(320L)
            .withEndAction { splashOverlay.visibility = View.GONE }
            .start()
    }

    private fun handleExternalOrPaymentUrl(url: String): Boolean {
        val lower = url.lowercase()
        val isExternalScheme = !lower.startsWith("http://") && !lower.startsWith("https://")
        val isWhatsapp = lower.startsWith("https://wa.me/") || lower.startsWith("https://api.whatsapp.com/")
        val isPlayOrBrokerExternal = lower.contains("play.google.com")
        if (isExternalScheme || isWhatsapp || isPlayOrBrokerExternal) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
            } catch (_: Exception) {
            }
            return true
        }
        return false
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val deepUrl = intent.data?.toString()
        if (deepUrl != null && deepUrl.startsWith("https://")) {
            webView.loadUrl(deepUrl)
        }
    }
}
