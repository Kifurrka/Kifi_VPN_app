package main

import (
	"flag"
	"log"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/cacggghp/vk-turn-proxy"
)

func main() {
	host := flag.String("turn", "", "override TURN server ip")
	port := flag.String("port", "", "override TURN port")
	listen := flag.String("listen", "127.0.0.1:9000", "listen on ip:port")
	vklink := flag.String("vk-link", "", "VK calls invite link")
	wb := flag.Bool("wb", false, "use WB Stream instead of VK")
	peerAddr := flag.String("peer", "", "peer server address (host:port)")
	n := flag.Int("n", 0, "connections to TURN (default 4)")
	udp := flag.Bool("udp", false, "connect to TURN with UDP")
	direct := flag.Bool("no-dtls", false, "connect without obfuscation")
	v1 := flag.Bool("v1", false, "use v1 server protocol")
	sessionIDFlag := flag.String("session-id", "", "override session ID (hex, 32 chars)")
	debugFlag := flag.Bool("debug", false, "enable debug logging")
	manualCaptchaFlag := flag.Bool("manual-captcha", false, "manual captcha only")
	flag.Parse()

	cfg := vkturnproxy.BridgeConfig{
		TurnHost:      *host,
		TurnPort:      *port,
		ListenAddr:    *listen,
		VkLink:        *vklink,
		PeerAddr:      *peerAddr,
		SessionIDHex:  strings.ReplaceAll(*sessionIDFlag, "-", ""),
		StreamCount:   *n,
		UseWB:         *wb,
		UseUDP:        *udp,
		NoDTLS:        *direct,
		ManualCaptcha: *manualCaptchaFlag,
		Debug:         *debugFlag,
		V1:            *v1,
	}

	if err := vkturnproxy.StartBridge(cfg); err != nil {
		log.Fatal(err)
	}

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGTERM, syscall.SIGINT)
	<-sig
	vkturnproxy.StopBridge()
	time.Sleep(500 * time.Millisecond)
}
