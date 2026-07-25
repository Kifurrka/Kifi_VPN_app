// Lifecycle exports for the c-shared olcRTC library.
//
// The upstream cmd/olcrtc-cgo/main.go only exposes short-lived Ping/Check.
// This file adds the long-running client lifecycle (Start/Stop/WaitReady/…)
// plus configuration setters and an Android socket-protector callback, so the
// Flutter client can drive olcRTC over FFI (desktop) and JNI (Android) exactly
// like go_plugin/vk_turn_proxy does.
package main

/*
#include <stdlib.h>

// olc_protect_cb mirrors internal/protect.Protector: returns non-zero to keep
// the socket, zero to reject it. Invoked from Go for every RTC/ICE socket.
typedef int (*olc_protect_cb)(int fd);

static int olc_invoke_protect(olc_protect_cb cb, int fd) {
    if (cb == 0) {
        return 1;
    }
    return cb(fd);
}
*/
import "C"

import (
	"sync"
	"unsafe"

	"github.com/openlibrecommunity/olcrtc/internal/protect"
	"github.com/openlibrecommunity/olcrtc/mobile"
)

// lastError holds the most recent lifecycle error message for OlcLastError.
var (
	lastErrMu sync.Mutex
	lastErr   string
)

func setLastError(err error) C.longlong {
	lastErrMu.Lock()
	if err != nil {
		lastErr = err.Error()
	} else {
		lastErr = ""
	}
	lastErrMu.Unlock()
	if err != nil {
		return C.longlong(-1)
	}
	return C.longlong(0)
}

// OlcLastError returns the last lifecycle error as a C string.
// The caller owns the returned pointer and must release it with OlcFreeString.
//
//export OlcLastError
func OlcLastError() *C.char {
	lastErrMu.Lock()
	msg := lastErr
	lastErrMu.Unlock()
	return C.CString(msg)
}

// OlcFreeString releases a C string returned by this library.
//
//export OlcFreeString
func OlcFreeString(p *C.char) {
	if p != nil {
		C.free(unsafe.Pointer(p))
	}
}

// OlcSetProviders registers built-in carriers, links, and transports.
// Safe to call multiple times; only the first call has effect.
//
//export OlcSetProviders
func OlcSetProviders() {
	mobile.SetProviders()
}

// OlcSetTransport selects the transport used by OlcStart: "vp8channel"
// (aliases "vp8") or "datachannel" (aliases "data"/"dc").
//
//export OlcSetTransport
func OlcSetTransport(transport *C.char) {
	mobile.SetTransport(goString(transport))
}

// OlcSetDNS selects the DNS server (host:port) used inside the tunnel.
//
//export OlcSetDNS
func OlcSetDNS(dns *C.char) {
	mobile.SetDNS(goString(dns))
}

// OlcSetWBToken sets the pre-issued wbstream account token (guest==false).
// Required for datachannel; empty keeps the anonymous guest flow.
//
//export OlcSetWBToken
func OlcSetWBToken(token *C.char) {
	mobile.SetWBToken(goString(token))
}

// OlcSetSocksListenHost sets the local bind host for the SOCKS5 listener.
// Use "0.0.0.0" to accept connections from other network interfaces (Android tun2socks).
//
//export OlcSetSocksListenHost
func OlcSetSocksListenHost(host *C.char) {
	mobile.SetSocksListenHost(goString(host))
}

// OlcSetVP8Options configures the vp8channel transport (FPS, batch size).
//
//export OlcSetVP8Options
func OlcSetVP8Options(fps C.longlong, batchSize C.longlong) {
	mobile.SetVP8Options(goInt(fps), goInt(batchSize))
}

// OlcSetLivenessOptions configures the control-stream ping/pong liveness that
// drives carrier reconnects. Values <= 0 reset that field to its default.
// Durations are milliseconds. Relaxing these prevents premature reconnects
// (e.g. a data-only datachannel session that hasn't started returning traffic).
//
//export OlcSetLivenessOptions
func OlcSetLivenessOptions(intervalMillis, timeoutMillis, failures C.longlong) {
	mobile.SetLivenessOptions(goInt(intervalMillis), goInt(timeoutMillis), goInt(failures))
}

// OlcSetDebug toggles verbose logging.
//
//export OlcSetDebug
func OlcSetDebug(enabled C.int) {
	mobile.SetDebug(enabled != 0)
}

// OlcStart launches the olcRTC client in the background.
// Returns 0 on success, -1 on error (see OlcLastError). socksUser/socksPass are empty for no auth.
//
//export OlcStart
func OlcStart(
	carrier *C.char,
	roomID *C.char,
	clientID *C.char,
	keyHex *C.char,
	socksPort C.longlong,
) C.longlong {
	err := mobile.Start(
		goString(carrier),
		goString(roomID),
		goString(clientID),
		goString(keyHex),
		goInt(socksPort),
		"",
		"",
	)
	return setLastError(err)
}

// OlcWaitReady blocks until the transport is connected and the SOCKS listener
// is ready, or the timeout elapses. Returns 0 on ready, -1 on error/timeout.
//
//export OlcWaitReady
func OlcWaitReady(timeoutMillis C.longlong) C.longlong {
	return setLastError(mobile.WaitReady(goInt(timeoutMillis)))
}

// OlcIsRunning returns 1 if the client is active, else 0.
//
//export OlcIsRunning
func OlcIsRunning() C.int {
	if mobile.IsRunning() {
		return 1
	}
	return 0
}

// OlcStop gracefully stops the client. Idempotent.
//
//export OlcStop
func OlcStop() {
	mobile.Stop()
}

// protectCB holds the registered Android socket-protector callback.
var (
	protectMu sync.Mutex
	protectCB C.olc_protect_cb
)

// OlcSetProtector installs an Android VPN socket protector callback.
// Pass a NULL/0 pointer to clear it. Must be set before OlcStart on Android.
//
//export OlcSetProtector
func OlcSetProtector(cb C.olc_protect_cb) {
	protectMu.Lock()
	protectCB = cb
	protectMu.Unlock()

	if cb == nil {
		protect.Protector = nil
		return
	}
	protect.Protector = func(fd int) bool {
		protectMu.Lock()
		current := protectCB
		protectMu.Unlock()
		if current == nil {
			return true
		}
		return C.olc_invoke_protect(current, C.int(fd)) != 0
	}
}
