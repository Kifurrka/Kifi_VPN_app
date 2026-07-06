package vkturnproxy

import (
	"encoding/json"
	"fmt"
	"sync"
	"sync/atomic"
)

const (
	StatusIdle         = "idle"
	StatusConnecting   = "connecting"
	StatusUdpListening = "udp_listening"
	StatusTurnReady    = "turn_ready"
	StatusRunning      = "running"
	StatusCaptcha      = "captcha_required"
	StatusError        = "error"
)

type bridgeStatus struct {
	mu           sync.RWMutex
	state        string
	phase        string
	phaseDetail  string
	sessionID    string
	listenAddr   string
	turnIPs      []string
	lastError    string
	ready        bool
	readyStreams int
}

var globalStatus bridgeStatus

func setBridgeState(state string) {
	globalStatus.mu.Lock()
	globalStatus.state = state
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}

func setBridgeSessionID(sessionID string) {
	globalStatus.mu.Lock()
	globalStatus.sessionID = sessionID
	globalStatus.mu.Unlock()
}

func setListenAddr(addr string) {
	globalStatus.mu.Lock()
	globalStatus.listenAddr = addr
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}

func clearListenAddr() {
	globalStatus.mu.Lock()
	globalStatus.listenAddr = ""
	globalStatus.mu.Unlock()
}

func setUdpListening() {
	globalStatus.mu.Lock()
	if globalStatus.state == StatusConnecting {
		globalStatus.state = StatusUdpListening
	}
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}

// markBridgeTunnelReady marks the relay as operational (TURN creds fetched, listener up).
func markBridgeTunnelReady() {
	globalStatus.mu.Lock()
	globalStatus.ready = true
	if globalStatus.state != StatusCaptcha {
		globalStatus.state = StatusRunning
		globalStatus.phase = PhaseReady
	}
	globalStatus.mu.Unlock()
}

func setBridgeError(err string) {
	globalStatus.mu.Lock()
	globalStatus.state = StatusError
	globalStatus.lastError = err
	globalStatus.mu.Unlock()
}

func recordTurnIP(ip string) {
	if ip == "" {
		return
	}
	globalStatus.mu.Lock()
	for _, existing := range globalStatus.turnIPs {
		if existing == ip {
			globalStatus.mu.Unlock()
			return
		}
	}
	globalStatus.turnIPs = append(globalStatus.turnIPs, ip)
	if len(globalStatus.turnIPs) == 1 {
		setBridgePhaseDetailLocked(PhaseTurnRelay, fmt.Sprintf("TURN relay активен (%s)", ip))
	}
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}

// markWgStreamRelayReady marks a stream's WG relay path as ready (DTLS + TURN).
func markWgStreamRelayReady(streamID int) {
	globalStatus.mu.Lock()
	globalStatus.readyStreams++
	if streamID == 0 {
		globalStatus.ready = true
		if globalStatus.state != StatusCaptcha {
			globalStatus.state = StatusRunning
			globalStatus.phase = PhaseReady
		}
	}
	globalStatus.mu.Unlock()
	if streamID == 0 {
		signalStream0Ready()
	}
	pushStatusToAndroid()
}

// markWgStreamRelayNotReady decrements live stream count when a relay reconnects.
func markWgStreamRelayNotReady(streamID int) {
	globalStatus.mu.Lock()
	if globalStatus.readyStreams > 0 {
		globalStatus.readyStreams--
	}
	if streamID == 0 {
		globalStatus.ready = false
	}
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}

func setBridgePhaseDetailLocked(phase, detail string) {
	applyBridgePhaseDetailLocked(phase, detail)
}

func markBridgeTunnelReadyLocked() {
	globalStatus.ready = true
	if globalStatus.state != StatusCaptcha {
		globalStatus.state = StatusRunning
		globalStatus.phase = PhaseReady
	}
}

func resetBridgeStatus() {
	globalStatus.mu.Lock()
	globalStatus.state = StatusIdle
	globalStatus.phase = ""
	globalStatus.phaseDetail = ""
	globalStatus.sessionID = ""
	globalStatus.listenAddr = ""
	globalStatus.turnIPs = nil
	globalStatus.lastError = ""
	globalStatus.ready = false
	globalStatus.readyStreams = 0
	globalStatus.mu.Unlock()
	resetPrefetchState()
	initStream0Ready()
	resetWgRelayCounters()
}

// StatusSnapshot is exported for JSON serialization.
type StatusSnapshot struct {
	State       string   `json:"state"`
	Phase       string   `json:"phase"`
	Detail      string   `json:"detail"`
	SessionID   string   `json:"session_id"`
	ListenAddr  string   `json:"listen_addr"`
	TurnIPs     []string `json:"turn_ips"`
	LastError    string   `json:"last_error"`
	Ready        bool     `json:"ready"`
	ReadyStreams int      `json:"ready_streams"`
	RedirectURI  string   `json:"redirect_uri,omitempty"`
}

func GetStatusSnapshot() StatusSnapshot {
	globalStatus.mu.RLock()
	defer globalStatus.mu.RUnlock()
	ips := append([]string(nil), globalStatus.turnIPs...)
	redirectURI := captchaRedirectURI()
	return StatusSnapshot{
		State:       globalStatus.state,
		Phase:       globalStatus.phase,
		Detail:      globalStatus.phaseDetail,
		SessionID:   globalStatus.sessionID,
		ListenAddr:  globalStatus.listenAddr,
		TurnIPs:     ips,
		LastError:    globalStatus.lastError,
		Ready:        globalStatus.ready,
		ReadyStreams: globalStatus.readyStreams,
		RedirectURI:  redirectURI,
	}
}

func GetStatusJSON() string {
	data, err := json.Marshal(GetStatusSnapshot())
	if err != nil {
		return `{"state":"error","last_error":"status marshal failed"}`
	}
	return string(data)
}

var (
	lastBridgeError atomic.Value
)

func setLastBridgeError(msg string) {
	lastBridgeError.Store(msg)
}

// SetLastBridgeError stores the last bridge error for JNI callers.
func SetLastBridgeError(msg string) {
	setLastBridgeError(msg)
}

func LastBridgeError() string {
	v, _ := lastBridgeError.Load().(string)
	return v
}
