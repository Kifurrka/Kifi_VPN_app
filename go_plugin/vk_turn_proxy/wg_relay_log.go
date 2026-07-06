package vkturnproxy

import (
	"sync/atomic"
)

var (
	wgRxFromClient atomic.Uint64
	wgTxToClient   atomic.Uint64
	wgRxFromTurn   atomic.Uint64
	wgTxToTurn     atomic.Uint64
)

func wgMsgTypeLabel(first byte) string {
	switch first {
	case 1:
		return "handshake_init"
	case 2:
		return "handshake_resp"
	case 3:
		return "cookie_reply"
	case 4:
		return "transport"
	default:
		return "unknown"
	}
}

func noteWgFromClient(n int, buf []byte) {
	if n <= 0 {
		return
	}
	count := wgRxFromClient.Add(1)
	if !isDebug {
		return
	}
	if count <= 5 || count%25 == 0 {
		kind := byte(0)
		if len(buf) > 0 {
			kind = buf[0]
		}
		bridgeDebugLog("[WG-RELAY] client→bridge #%d bytes=%d type=%s", count, n, wgMsgTypeLabel(kind))
	}
}

func noteWgToClient(n int, buf []byte) {
	if n <= 0 {
		return
	}
	count := wgTxToClient.Add(1)
	if !isDebug {
		return
	}
	if count <= 5 || count%25 == 0 {
		kind := byte(0)
		if len(buf) > 0 {
			kind = buf[0]
		}
		bridgeDebugLog("[WG-RELAY] bridge→client #%d bytes=%d type=%s", count, n, wgMsgTypeLabel(kind))
	}
}

func noteWgToTurn(n int) {
	if n <= 0 {
		return
	}
	count := wgTxToTurn.Add(1)
	if !isDebug {
		return
	}
	if count <= 5 || count%25 == 0 {
		bridgeDebugLog("[WG-RELAY] bridge→VPS #%d bytes=%d", count, n)
	}
}

func noteWgFromTurn(n int, buf []byte) {
	if n <= 0 {
		return
	}
	count := wgRxFromTurn.Add(1)
	if !isDebug {
		return
	}
	if count <= 5 || count%25 == 0 {
		kind := byte(0)
		if len(buf) > 0 {
			kind = buf[0]
		}
		bridgeDebugLog("[WG-RELAY] VPS→bridge #%d bytes=%d type=%s", count, n, wgMsgTypeLabel(kind))
	}
}

func resetWgRelayCounters() {
	wgRxFromClient.Store(0)
	wgTxToClient.Store(0)
	wgRxFromTurn.Store(0)
	wgTxToTurn.Store(0)
}
