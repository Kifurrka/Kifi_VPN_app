//go:build cgo

package main

/*
#include <stdlib.h>
*/
import "C"
import (
	"strings"
	"unsafe"

	"github.com/cacggghp/vk-turn-proxy"
)

func cstr(s string) *C.char { return C.CString(s) }

func gostr(p *C.char) string {
	if p == nil {
		return ""
	}
	return C.GoString(p)
}

//export VkTurnStart
func VkTurnStart(
	vkLink *C.char,
	peerAddr *C.char,
	sessionIDHex *C.char,
	listenAddr *C.char,
	turnHost *C.char,
	turnPort *C.char,
	streamCount C.int,
	useWB C.int,
	useUDP C.int,
	noDTLS C.int,
	v1 C.int,
	manualCaptcha C.int,
	debug C.int,
	networkHandle C.longlong,
) C.int {
	cfg := vkturnproxy.BridgeConfig{
		VkLink:          gostr(vkLink),
		PeerAddr:        gostr(peerAddr),
		SessionIDHex:    strings.ReplaceAll(gostr(sessionIDHex), "-", ""),
		ListenAddr:      gostr(listenAddr),
		ListenBasePort:  9000,
		ParallelTunnels: 1,
		TurnHost:        gostr(turnHost),
		TurnPort:        gostr(turnPort),
		StreamCount:     int(streamCount),
		UseWB:         useWB != 0,
		UseUDP:        useUDP != 0,
		NoDTLS:        noDTLS != 0,
		V1:            v1 != 0,
		ManualCaptcha: manualCaptcha != 0,
		Debug:         debug != 0,
		NetworkHandle: int64(networkHandle),
	}
	if err := vkturnproxy.StartBridge(cfg); err != nil {
		vkturnproxy.SetLastBridgeError(err.Error())
		return -1
	}
	return 0
}

//export VkTurnStop
func VkTurnStop() {
	vkturnproxy.StopBridge()
}

//export VkTurnNotifyNetworkChange
func VkTurnNotifyNetworkChange() {
	vkturnproxy.NotifyNetworkChange()
}

//export VkTurnSubmitCaptchaToken
func VkTurnSubmitCaptchaToken(token *C.char) C.int {
	if vkturnproxy.SubmitCaptchaToken(gostr(token)) {
		return 0
	}
	return -1
}

//export VkTurnGetStatusJSON
func VkTurnGetStatusJSON() *C.char {
	return cstr(vkturnproxy.GetStatusJSON())
}

//export VkTurnLastError
func VkTurnLastError() *C.char {
	return cstr(vkturnproxy.LastBridgeError())
}

//export VkTurnFreeCString
func VkTurnFreeCString(s *C.char) {
	if s != nil {
		C.free(unsafe.Pointer(s))
	}
}

func main() {}
