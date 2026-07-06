package vkturnproxy

import "fmt"

// Bridge phase codes (machine-readable, mirrored in Flutter).
const (
	PhaseBootstrap  = "bootstrap"
	PhaseUdpListen  = "udp_listen"
	PhaseDtls       = "dtls"
	PhaseVkAuth     = "vk_auth"
	PhaseVkCaptcha  = "vk_captcha"
	PhaseVkLockout  = "vk_lockout"
	PhaseTurnCreds  = "turn_creds"
	PhaseTurnDial   = "turn_dial"
	PhaseTurnRelay  = "turn_relay"
	PhaseReady      = "ready"
	PhaseRetry      = "retry"
)

func phaseRank(phase string) int {
	switch phase {
	case PhaseBootstrap:
		return 10
	case PhaseUdpListen:
		return 20
	case PhaseDtls, PhaseVkAuth:
		return 30
	case PhaseVkCaptcha, PhaseVkLockout:
		return 35
	case PhaseTurnCreds:
		return 40
	case PhaseRetry:
		return 42
	case PhaseTurnDial:
		return 45
	case PhaseTurnRelay, PhaseReady:
		return 50
	default:
		return 0
	}
}

func phaseAlwaysOverrides(phase string) bool {
	return phase == PhaseVkCaptcha || phase == PhaseVkLockout
}

func applyBridgePhaseDetailLocked(phase, detail string) {
	newRank := phaseRank(phase)
	curRank := phaseRank(globalStatus.phase)

	if phaseAlwaysOverrides(phase) || newRank >= curRank || globalStatus.phase == "" {
		globalStatus.phase = phase
	}
	if detail != "" {
		globalStatus.phaseDetail = detail
	}
}

func setBridgePhase(phase string) {
	setBridgePhaseDetail(phase, "")
}

func setBridgePhaseDetail(phase, detail string) {
	globalStatus.mu.Lock()
	applyBridgePhaseDetailLocked(phase, detail)
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}

func setBridgeActivity(detail string) {
	if detail == "" {
		return
	}
	globalStatus.mu.Lock()
	globalStatus.phaseDetail = detail
	globalStatus.lastError = detail
	globalStatus.mu.Unlock()
}

func setBridgeLockout(seconds int) {
	globalStatus.mu.Lock()
	globalStatus.phase = PhaseVkLockout
	if seconds > 0 {
		globalStatus.phaseDetail = fmt.Sprintf("Пауза %d с после капчи/лимита VK API", seconds)
	} else {
		globalStatus.phaseDetail = "Пауза после капчи/лимита VK API"
	}
	globalStatus.mu.Unlock()
	pushStatusToAndroid()
}
