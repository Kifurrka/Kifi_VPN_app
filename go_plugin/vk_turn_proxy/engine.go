package vkturnproxy

import (
	"context"
	"crypto/tls"
	"fmt"
	"log"
	"net"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/bschaatsbergen/dnsdialer"
	"github.com/google/uuid"
)

// BridgeConfig mirrors vk-turn-proxy CLI flags.
type BridgeConfig struct {
	TurnHost        string
	TurnPort        string
	ListenAddr      string
	ListenBasePort  int
	ParallelTunnels int
	VkLink          string
	PeerAddr        string
	SessionIDHex    string
	StreamCount     int
	UseWB           bool
	UseUDP          bool
	NoDTLS          bool
	ManualCaptcha   bool
	Debug           bool
	V1              bool
	NetworkHandle   int64
}

var (
	bridgeMu          sync.Mutex
	startStopMu       sync.Mutex
	bridgeCancel      context.CancelFunc
	bridgeDone        chan struct{}
	activeListenConns []net.PacketConn
	activeListenAddr  string
)

const (
	bridgeStopTimeout     = 15 * time.Second
	listenPoolBindRetries = 40
	listenPoolRetryDelay  = 200 * time.Millisecond
)

func isAddrInUse(err error) bool {
	if err == nil {
		return false
	}
	return strings.Contains(err.Error(), "address already in use")
}

func closeActiveListenConnsLocked() {
	for _, c := range activeListenConns {
		_ = c.Close()
	}
	activeListenConns = nil
}

func waitBridgeStopped(done chan struct{}, timeout time.Duration) {
	if done == nil {
		return
	}
	select {
	case <-done:
	case <-time.After(timeout):
		log.Printf("vk-turn-proxy: previous bridge did not stop within %s", timeout)
	}
}

func listenUDPRelay(addr string) (net.PacketConn, error) {
	lc := net.ListenConfig{
		Control: func(network, address string, c syscall.RawConn) error {
			return c.Control(listenSocketControl)
		},
	}
	return lc.ListenPacket(context.Background(), "udp4", addr)
}

// shutdownBridge stops any running bridge and closes all relay listeners.
func shutdownBridge() {
	bridgeMu.Lock()
	cancel := bridgeCancel
	done := bridgeDone
	bridgeCancel = nil
	bridgeDone = nil
	globalAppCancel = nil
	stale := activeListenConns
	activeListenConns = nil
	activeListenAddr = ""
	bridgeMu.Unlock()

	if cancel != nil {
		cancel()
		waitBridgeStopped(done, bridgeStopTimeout)
	}
	for _, c := range stale {
		_ = c.Close()
	}
}

// StartBridge launches the vk-turn-proxy client loop in the background.
func StartBridge(cfg BridgeConfig) error {
	startStopMu.Lock()
	defer startStopMu.Unlock()

	if cfg.PeerAddr == "" {
		return fmt.Errorf("peer address is required")
	}
	if !cfg.UseWB && cfg.VkLink == "" {
		return fmt.Errorf("vk link is required unless WB mode is enabled")
	}
	if cfg.ListenAddr == "" {
		cfg.ListenAddr = "127.0.0.1:9000"
	}
	if cfg.ListenBasePort <= 0 {
		cfg.ListenBasePort = parseListenBasePort(cfg.ListenAddr)
	}
	if cfg.StreamCount <= 0 {
		cfg.StreamCount = 16
	}
	if cfg.StreamCount > 22 {
		cfg.StreamCount = 22
	}

	isDebug = cfg.Debug
	manualCaptcha = cfg.ManualCaptcha
	autoCaptchaSliderPOC = !manualCaptcha

	shutdownBridge()

	bridgeMu.Lock()
	listenConns, boundAddr, err := waitForListenPool(cfg.ListenBasePort, 1)
	if err != nil {
		bridgeMu.Unlock()
		setBridgeError(err.Error())
		setLastBridgeError(err.Error())
		return err
	}
	activeListenConns = listenConns
	activeListenAddr = boundAddr
	log.Printf("vk-turn-proxy: UDP relay hub listening on %s (%d TURN streams)", boundAddr, cfg.StreamCount)

	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	bridgeCancel = cancel
	bridgeDone = done
	globalAppCancel = cancel
	bridgeMu.Unlock()

	resetBridgeStatus()
	setListenAddr(boundAddr)
	setBridgeState(StatusConnecting)
	setBridgePhaseDetail(PhaseBootstrap, "Инициализация VK TURN proxy")
	setLastBridgeError("")

	go func() {
		defer close(done)
		err := runBridge(ctx, cfg, listenConns)
		if err != nil && ctx.Err() == nil {
			setBridgeError(err.Error())
			setLastBridgeError(err.Error())
		}
		bridgeMu.Lock()
		for i, c := range activeListenConns {
			if i < len(listenConns) && c == listenConns[i] {
				_ = c.Close()
			}
		}
		activeListenConns = nil
		if bridgeDone == done {
			bridgeCancel = nil
			bridgeDone = nil
			globalAppCancel = nil
		}
		bridgeMu.Unlock()
		if ctx.Err() != nil {
			resetBridgeStatus()
		}
	}()

	return nil
}

// StopBridge cancels a running bridge and waits until its UDP listener is released.
func StopBridge() {
	startStopMu.Lock()
	defer startStopMu.Unlock()
	shutdownBridge()
	clearListenAddr()
	resetBridgeStatus()
}

func runBridge(ctx context.Context, cfg BridgeConfig, listenConns []net.PacketConn) error {
	isDebug = cfg.Debug
	manualCaptcha = cfg.ManualCaptcha
	autoCaptchaSliderPOC = !manualCaptcha

	initAndroidDNS(cfg.NetworkHandle)
	initStream0Ready()

	peerHost, peerPort, err := net.SplitHostPort(cfg.PeerAddr)
	if err != nil {
		return fmt.Errorf("invalid peer address: %w", err)
	}
	if ip := net.ParseIP(peerHost); ip == nil {
		resolved, resolveErr := hostCache.Resolve(ctx, peerHost)
		if resolveErr != nil {
			return fmt.Errorf("resolve peer %s: %w", peerHost, resolveErr)
		}
		cfg.PeerAddr = net.JoinHostPort(resolved, peerPort)
	}

	peer, err := net.ResolveUDPAddr("udp", cfg.PeerAddr)
	if err != nil {
		return err
	}

	var link string
	var getCreds getCredsFunc

	dialer := dnsdialer.New(
		dnsdialer.WithResolvers("77.88.8.8:53", "77.88.8.1:53", "8.8.8.8:53", "8.8.4.4:53", "1.1.1.1:53", "1.0.0.1:53"),
		dnsdialer.WithStrategy(dnsdialer.Fallback{}),
		dnsdialer.WithCache(100, 10*time.Hour, 10*time.Hour),
	)

	if cfg.UseWB {
		link = "wb"
		getCreds = func(c context.Context, lk string, streamID int) (string, string, string, error) {
			return getCredsCached(c, lk, streamID, wbFetch)
		}
	} else {
		parts := strings.Split(cfg.VkLink, "join/")
		link = parts[len(parts)-1]
		getCreds = func(c context.Context, lk string, streamID int) (string, string, string, error) {
			return getVkCredsCached(c, lk, streamID, dialer)
		}
	}

	if idx := strings.IndexAny(link, "/?#"); idx != -1 {
		link = link[:idx]
	}

	params := &turnParams{
		host:     cfg.TurnHost,
		port:     cfg.TurnPort,
		link:     link,
		udp:      cfg.UseUDP,
		streamID: 0,
		getCreds: getCreds,
	}

	var sessionID []byte
	if cfg.SessionIDHex != "" {
		sessionID = make([]byte, 16)
		if _, err := fmt.Sscanf(cfg.SessionIDHex, "%x", &sessionID); err != nil {
			return fmt.Errorf("invalid session ID: %w", err)
		}
	} else {
		sessionID, _ = uuid.New().MarshalBinary()
	}
	log.Printf("Session ID: %x", sessionID)
	setBridgeSessionID(fmt.Sprintf("%x", sessionID))

	setUdpListening()
	setBridgePhaseDetail(PhaseUdpListen, fmt.Sprintf("UDP relay слушает %s", activeListenAddr))

	if !cfg.UseWB {
		if err := prefetchCredentialGroups(ctx, link, cfg.StreamCount, dialer); err != nil {
			return err
		}
	}

	streams := make([]*wgStream, cfg.StreamCount)
	for i := 0; i < cfg.StreamCount; i++ {
		streams[i] = &wgStream{
			id: i,
			in: make(chan []byte, 2048),
		}
	}
	hubConn := listenConns[0]
	startHubIngress(ctx, streams, hubConn)

	var sharedCert *tls.Certificate
	if !cfg.NoDTLS {
		cert, certErr := generateSharedDTLSCert()
		if certErr != nil {
			return fmt.Errorf("DTLS certificate: %w", certErr)
		}
		sharedCert = cert
	}

	stream0Ready := stream0ReadyChannel()
	wg1 := sync.WaitGroup{}

	wg1.Add(1)
	go func() {
		defer wg1.Done()
		runWgStream(ctx, streams[0], hubConn, peer, params, cfg.NoDTLS, cfg.V1, sessionID, sharedCert)
	}()

	select {
	case <-stream0Ready:
	case <-ctx.Done():
		return ctx.Err()
	case <-time.After(120 * time.Second):
		msg := "Сбой маскировки. TURN-сервер недоступен. Проверьте интернет или попробуйте позже."
		setLastBridgeError(msg)
		setBridgePhaseDetail(PhaseTurnRelay, msg)
		return fmt.Errorf("timeout waiting for stream 0 TURN relay")
	}

	// stagger: avoid VK creds/TURN allocation burst
	for i := 1; i < cfg.StreamCount; i++ {
		idx := i
		wg1.Add(1)
		go func() {
			defer wg1.Done()
			time.Sleep(200 * time.Millisecond * time.Duration(idx))
			runWgStream(ctx, streams[idx], hubConn, peer, params, cfg.NoDTLS, cfg.V1, sessionID, sharedCert)
		}()
	}

	wg1.Wait()
	return ctx.Err()
}
