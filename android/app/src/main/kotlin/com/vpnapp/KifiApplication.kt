package com.vpnapp

import io.flutter.app.FlutterApplication

/**
 * Custom Application placeholder for process-wide native/runtime setup.
 *
 * NOTE: it previously set `GODEBUG=asyncpreemptoff=1` to work around a
 * "fatal error: unexpected signal during runtime execution" seen when a third
 * Go `c-shared` runtime (libolcrtc.so) started alongside hiddify-core and
 * libvkturnproxy.so. Disabling VkTurnProxyPlugin (MainActivity) removed the
 * clash, so only two Go runtimes coexist and the GODEBUG tweak — which hurts
 * hiddify-core's goroutine scheduling — is no longer needed. Re-add it here in
 * attachBaseContext (before any loadLibrary) only if the crash resurfaces.
 */
class KifiApplication : FlutterApplication()
