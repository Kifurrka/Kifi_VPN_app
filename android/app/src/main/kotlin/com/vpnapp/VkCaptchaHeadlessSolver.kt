package com.vpnapp

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebView
import android.webkit.WebViewClient

/**
 * Solves the VK "not a robot" checkbox captcha in a headless, off-screen WebView
 * hosted by the app process (kept alive by the foreground VPN service). Because
 * it needs no Activity/foreground, it works while the app is backgrounded — the
 * "press and forget" path. It reuses the exact JS that the visible Flutter sheet
 * used (intercept captchaNotRobot.check + auto-click #not-robot-captcha-checkbox),
 * clicking in a real browser fingerprint so VK accepts it.
 *
 * On success it forwards the token straight to the Go bridge; on failure it just
 * tears down and lets the existing foreground sheet / notification fall back.
 */
object VkCaptchaHeadlessSolver {
    private const val TAG = "VkCaptchaHeadless"
    private const val TIMEOUT_MS = 20_000L

    // A real viewport so Chromium lays out the captcha even with no window.
    private const val VIEW_W = 1080
    private const val VIEW_H = 1920

    private val main = Handler(Looper.getMainLooper())

    @Volatile private var webView: WebView? = null
    @Volatile private var currentUri: String? = null
    private var timeoutRunnable: Runnable? = null

    /** Trigger a solve for [redirectUri]; no-op if already solving that URI. */
    fun solve(context: Context, redirectUri: String) {
        if (redirectUri.isEmpty()) return
        main.post { startLocked(context.applicationContext, redirectUri) }
    }

    /** Stop any in-flight solve (captcha cleared, tunnel down, etc.). */
    fun cancel() {
        main.post { teardownLocked() }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun startLocked(context: Context, redirectUri: String) {
        if (currentUri == redirectUri && webView != null) return
        // A different captcha arrived — replace the previous solver.
        teardownLocked()
        currentUri = redirectUri
        Log.i(TAG, "headless solve start")

        val wv = WebView(context)
        webView = wv
        wv.settings.javaScriptEnabled = true
        wv.settings.domStorageEnabled = true
        wv.addJavascriptInterface(Bridge(redirectUri), "AndroidCaptcha")
        wv.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                view?.evaluateJavascript(INTERCEPT_JS, null)
                view?.evaluateJavascript(AUTO_SOLVE_JS, null)
            }
        }
        // Give the off-screen WebView a real size so the page lays out.
        wv.measure(
            View.MeasureSpec.makeMeasureSpec(VIEW_W, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(VIEW_H, View.MeasureSpec.EXACTLY),
        )
        wv.layout(0, 0, VIEW_W, VIEW_H)
        wv.loadUrl(redirectUri)

        timeoutRunnable = Runnable {
            Log.w(TAG, "headless solve timed out — leaving fallback to foreground/notification")
            teardownLocked()
        }.also { main.postDelayed(it, TIMEOUT_MS) }
    }

    private fun teardownLocked() {
        timeoutRunnable?.let { main.removeCallbacks(it) }
        timeoutRunnable = null
        webView?.let { wv ->
            try {
                wv.stopLoading()
                wv.removeJavascriptInterface("AndroidCaptcha")
                wv.destroy()
            } catch (e: Exception) {
                Log.w(TAG, "teardown: ${e.message}")
            }
        }
        webView = null
        currentUri = null
    }

    private fun onToken(uri: String, token: String) {
        if (token.isEmpty()) return
        Log.i(TAG, "headless got success_token — submitting")
        // Submit off the main thread; the bridge send can block up to 5s.
        Thread {
            try {
                VkTurnProxyNative.nativeSubmitCaptchaToken(token)
            } catch (e: Exception) {
                Log.w(TAG, "submit failed: ${e.message}")
            }
        }.start()
        main.post { if (currentUri == uri) teardownLocked() }
    }

    /** JS-facing bridge. [uri] pins the token to the captcha it was solving. */
    private class Bridge(private val uri: String) {
        @JavascriptInterface
        fun postMessage(message: String) {
            if (message.startsWith("DIAG:")) {
                Log.i(TAG, message.substring(5))
                return
            }
            onToken(uri, message)
        }
    }

    // ── JS (kept identical to the proven Flutter sheet, only the channel name
    //    differs: AndroidCaptcha instead of FlutterCaptchaChannel) ────────────

    private const val INTERCEPT_JS = """
(function() {
  function postToken(token) {
    if (!token) return;
    try { AndroidCaptcha.postMessage(String(token)); } catch (e) {}
  }
  function extractToken(data) {
    if (!data) return null;
    if (data.response && data.response.success_token) return data.response.success_token;
    if (data.success_token) return data.success_token;
    return null;
  }
  if (!XMLHttpRequest.prototype.__vkCaptchaPatched) {
    XMLHttpRequest.prototype.__vkCaptchaPatched = true;
    var origOpen = XMLHttpRequest.prototype.open;
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open = function() {
      this._vkCaptchaUrl = arguments[1];
      return origOpen.apply(this, arguments);
    };
    XMLHttpRequest.prototype.send = function() {
      var xhr = this;
      var url = xhr._vkCaptchaUrl;
      if (url && String(url).indexOf('captchaNotRobot.check') !== -1) {
        xhr.addEventListener('load', function() {
          try {
            var token = extractToken(JSON.parse(xhr.responseText));
            if (token) postToken(token);
          } catch (e) {}
        });
      }
      return origSend.apply(this, arguments);
    };
  }
  if (window.fetch && !window.fetch.__vkCaptchaPatched) {
    var origFetch = window.fetch;
    window.fetch = function() {
      var url = arguments[0];
      if (typeof url === 'object' && url && url.url) url = url.url;
      var p = origFetch.apply(this, arguments);
      if (typeof url === 'string' && url.indexOf('captchaNotRobot.check') !== -1) {
        p.then(function(response) { return response.clone().json(); })
         .then(function(data) {
           var token = extractToken(data);
           if (token) postToken(token);
         }).catch(function() {});
      }
      return p;
    };
    window.fetch.__vkCaptchaPatched = true;
  }
})();
"""

    private const val AUTO_SOLVE_JS = """
(function() {
  if (window.__vkAutoSolveStarted) return;
  window.__vkAutoSolveStarted = true;
  function diag(msg) {
    try { AndroidCaptcha.postMessage('DIAG:' + msg); } catch (e) {}
  }
  function pointerSeq(el) {
    try {
      var r = el.getBoundingClientRect();
      var cx = r.left + r.width / 2, cy = r.top + r.height / 2;
      var base = { bubbles: true, cancelable: true, view: window,
                   clientX: cx, clientY: cy, button: 0 };
      ['pointerdown','mousedown','pointerup','mouseup','click'].forEach(function(type, i) {
        setTimeout(function() {
          var Ctor = type.indexOf('pointer') === 0 ? PointerEvent : MouseEvent;
          try { el.dispatchEvent(new Ctor(type, base)); } catch (e) {
            try { el.dispatchEvent(new MouseEvent(type, base)); } catch (e2) {}
          }
        }, i * (40 + Math.floor(Math.random() * 40)));
      });
    } catch (e) {}
  }
  function solve(input) {
    try { input.focus(); } catch (e) {}
    setTimeout(function() { try { input.click(); } catch (e) {} }, 60);
    var box = input.closest('label') ||
              document.querySelector('label[for="' + input.id + '"]');
    if (box) setTimeout(function() { pointerSeq(box); }, 140);
  }
  var attempts = 0;
  var dumped = false;
  var timer = setInterval(function() {
    attempts++;
    var input = document.getElementById('not-robot-captcha-checkbox') ||
                document.querySelector('input[aria-label*="robot" i]') ||
                document.querySelector('[role="checkbox"]');
    if (input) {
      diag('checkbox found (poll ' + attempts + ')');
      setTimeout(function() { solve(input); }, 300 + Math.floor(Math.random() * 500));
      clearInterval(timer);
      return;
    }
    if (!dumped && attempts === 6) {
      dumped = true;
      var root = document.querySelector('[class*="CheckboxPopupCaptcha" i]') || document.body;
      diag('no checkbox; container=' + (root ? root.outerHTML.slice(0, 500) : 'none'));
    }
    if (attempts >= 20) clearInterval(timer);
  }, 400);
})();
"""
}
