package vkturnproxy

import (
	"context"
	"crypto/tls"
	"fmt"
	"log"
	"net"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/cbeuw/connutil"
	"github.com/pion/dtls/v3"
	"github.com/pion/logging"
	"github.com/pion/turn/v5"
	"github.com/pion/dtls/v3/pkg/crypto/selfsign"
)

const wgPacketBuffMax = 2048

var wgPacketPool = sync.Pool{
	New: func() interface{} {
		return make([]byte, wgPacketBuffMax)
	},
}

type wgStream struct {
	id    int
	in    chan []byte
	ready atomic.Bool
	peer  atomic.Pointer[net.Addr]
}

func wgStreamMarkNotReady(s *wgStream) {
	if s.ready.Swap(false) {
		markWgStreamRelayNotReady(s.id)
	}
}

func runWgStream(
	ctx context.Context,
	s *wgStream,
	listenConn net.PacketConn,
	peer *net.UDPAddr,
	params *turnParams,
	noDTLS, v1 bool,
	sessionID []byte,
	cert *tls.Certificate,
) {
	tp := *params
	tp.streamID = s.id

	// Smart top-up bookkeeping (single goroutine per stream — no locking needed).
	failStreak := 0
	topups := 0

	for {
		select {
		case <-ctx.Done():
			return
		default:
		}

		wgStreamMarkNotReady(s)
		err := runWgStreamSession(ctx, s, listenConn, peer, &tp, noDTLS, v1, sessionID, cert)
		if ctx.Err() != nil {
			return
		}
		if err == nil {
			failStreak = 0
			continue
		}
		if strings.Contains(err.Error(), "FATAL_CAPTCHA") {
			log.Printf("[STREAM %d] Fatal manual captcha error. Shutting down.", s.id)
			if globalAppCancel != nil {
				globalAppCancel()
			}
			return
		}
		if strings.Contains(err.Error(), "CAPTCHA_WAIT_REQUIRED") {
			if !strings.Contains(err.Error(), "global lockout active") {
				log.Printf("[STREAM %d] Backing off 60s to avoid IP ban...", s.id)
				setBridgeLockout(60)
				select {
				case <-ctx.Done():
					return
				case <-time.After(60 * time.Second):
				}
			} else {
				lockoutEnd := globalCaptchaLockout.Load()
				sleepDuration := time.Until(time.Unix(lockoutEnd, 0))
				if sleepDuration < 0 {
					sleepDuration = 5 * time.Second
				}
				setBridgeLockout(int(sleepDuration.Seconds()))
				select {
				case <-ctx.Done():
					return
				case <-time.After(sleepDuration):
				}
			}
			continue
		}
		log.Printf("[STREAM %d] %s", s.id, err)
		setBridgePhaseDetail(PhaseRetry, fmt.Sprintf("stream %d: %s", s.id, err))
		setBridgeActivity(err.Error())

		// Smart top-up: if this stream keeps failing, it is likely pinned to a
		// saturated relay. Move it to a fresh credentials group so the next
		// attempt allocates a new relay instead of hammering the busy one.
		failStreak++
		if failStreak >= topupFailThreshold && topups < maxTopupPerStream {
			topups++
			failStreak = 0
			reassignStreamToFreshRelay(s.id)
			log.Printf("[STREAM %d] top-up: reassigning to a fresh relay (attempt %d/%d)",
				s.id, topups, maxTopupPerStream)
		}

		select {
		case <-ctx.Done():
			return
		case <-time.After(2 * time.Second):
		}
	}
}

func runWgStreamSession(
	ctx context.Context,
	s *wgStream,
	listenConn net.PacketConn,
	peer *net.UDPAddr,
	turnParams *turnParams,
	noDTLS, v1 bool,
	sessionID []byte,
	cert *tls.Certificate,
) error {
	relayConn, releaseRelay, err := allocateTurnRelay(ctx, turnParams, peer)
	if err != nil {
		return err
	}
	defer releaseRelay()

	defer func() {
		wgStreamMarkNotReady(s)
	}()

	sCtx, sCancel := context.WithCancel(ctx)
	defer sCancel()

	if noDTLS {
		return runWgStreamNoDTLS(sCtx, s, listenConn, peer, relayConn)
	}
	return runWgStreamDTLS(sCtx, s, listenConn, peer, relayConn, sessionID, byte(s.id), v1, cert)
}

func allocateTurnRelay(ctx context.Context, turnParams *turnParams, peer *net.UDPAddr) (net.PacketConn, func(), error) {
	setBridgePhaseDetail(PhaseTurnCreds, fmt.Sprintf("Получение TURN credentials (stream %d)", turnParams.streamID))
	user, pass, url, err := turnParams.getCreds(ctx, turnParams.link, turnParams.streamID)
	if err != nil {
		return nil, nil, fmt.Errorf("failed to get TURN credentials: %s", err)
	}
	urlhost, urlport, err := net.SplitHostPort(url)
	if err != nil {
		return nil, nil, fmt.Errorf("failed to parse TURN server address: %s", err)
	}
	if turnParams.host != "" {
		urlhost = turnParams.host
	}
	if turnParams.port != "" {
		urlport = turnParams.port
	}
	if net.ParseIP(urlhost) == nil {
		if resolved, resolveErr := hostCache.Resolve(ctx, urlhost); resolveErr == nil {
			urlhost = resolved
		}
	}
	turnServerAddr := net.JoinHostPort(urlhost, urlport)
	turnServerUdpAddr, err := net.ResolveUDPAddr("udp", turnServerAddr)
	if err != nil {
		return nil, nil, fmt.Errorf("failed to resolve TURN server address: %s", err)
	}
	turnServerAddr = turnServerUdpAddr.String()
	recordTurnIP(turnServerUdpAddr.IP.String())
	log.Printf("[STREAM %d] TURN server IP: %s", turnParams.streamID, turnServerUdpAddr.IP)
	setBridgePhaseDetail(PhaseTurnDial, fmt.Sprintf("Подключение к TURN %s (stream %d)", turnServerAddr, turnParams.streamID))

	protectedDialer := net.Dialer{
		Timeout:   5 * time.Second,
		KeepAlive: 30 * time.Second,
		Control:   protectControl,
	}
	dialCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()

	var turnConn net.PacketConn
	if turnParams.udp {
		packetConn, err := protectedDialer.DialContext(dialCtx, "udp", turnServerAddr)
		if err != nil {
			return nil, nil, fmt.Errorf("failed to connect to TURN server: %s", err)
		}
		conn, ok := packetConn.(*net.UDPConn)
		if !ok {
			_ = packetConn.Close()
			return nil, nil, fmt.Errorf("unexpected UDP conn type")
		}
		turnConn = &connectedUDPConn{conn}
	} else {
		conn, err := protectedDialer.DialContext(dialCtx, "tcp", turnServerAddr)
		if err != nil {
			return nil, nil, fmt.Errorf("failed to connect to TURN server: %s", err)
		}
		turnConn = turn.NewSTUNConn(conn)
	}

	var addrFamily turn.RequestedAddressFamily
	if peer.IP.To4() != nil {
		addrFamily = turn.RequestedAddressFamilyIPv4
	} else {
		addrFamily = turn.RequestedAddressFamilyIPv6
	}

	client, err := turn.NewClient(&turn.ClientConfig{
		STUNServerAddr:         turnServerAddr,
		TURNServerAddr:         turnServerAddr,
		Conn:                   turnConn,
		Username:               user,
		Password:               pass,
		RequestedAddressFamily: addrFamily,
		LoggerFactory:          logging.NewDefaultLoggerFactory(),
	})
	if err != nil {
		_ = turnConn.Close()
		return nil, nil, fmt.Errorf("failed to create TURN client: %s", err)
	}

	if err := client.Listen(); err != nil {
		client.Close()
		_ = turnConn.Close()
		return nil, nil, fmt.Errorf("failed to listen: %s", err)
	}

	relayConn, err := client.Allocate()
	if err != nil {
		if isAuthError(err) {
			handleAuthError(turnParams.streamID)
		}
		client.Close()
		_ = turnConn.Close()
		return nil, nil, fmt.Errorf("failed to allocate: %s", err)
	}

	log.Printf("[STREAM %d] relayed-address=%s", turnParams.streamID, relayConn.LocalAddr().String())
	release := func() {
		_ = relayConn.Close()
		client.Close()
		_ = turnConn.Close()
	}
	return relayConn, release, nil
}

func runWgStreamNoDTLS(
	ctx context.Context,
	s *wgStream,
	listenConn net.PacketConn,
	peer *net.UDPAddr,
	relayConn net.PacketConn,
) error {
	wg := sync.WaitGroup{}
	wg.Add(2)
	sCtx, sCancel := context.WithCancel(ctx)
	defer sCancel()
	context.AfterFunc(sCtx, func() {
		_ = relayConn.SetDeadline(time.Now())
	})

	go func() {
		defer wg.Done()
		defer sCancel()
		for {
			select {
			case <-sCtx.Done():
				return
			case b := <-s.in:
				noteWgToTurn(len(b))
				_, err := relayConn.WriteTo(b, peer)
				wgPacketPool.Put(b[:cap(b)])
				if err != nil {
					log.Printf("[STREAM %d] TX error: %v", s.id, err)
					return
				}
			}
		}
	}()

	go func() {
		defer wg.Done()
		defer sCancel()
		buf := make([]byte, wgPacketBuffMax)
		for {
			n, from, err := relayConn.ReadFrom(buf)
			if err != nil {
				if sCtx.Err() != nil {
					return
				}
				log.Printf("[STREAM %d] RX error: %v", s.id, err)
				return
			}
			if from.String() != peer.String() {
				continue
			}
			noteWgFromTurn(n, buf)
			addr := s.peer.Load()
			if addr == nil {
				continue
			}
			if _, err := listenConn.WriteTo(buf[:n], *addr); err != nil {
				log.Printf("[STREAM %d] RX write error: %v", s.id, err)
				return
			}
			noteWgToClient(n, buf)
		}
	}()

	s.ready.Store(true)
	markWgStreamRelayReady(s.id)
	wg.Wait()
	return sCtx.Err()
}

func runWgStreamDTLS(
	ctx context.Context,
	s *wgStream,
	listenConn net.PacketConn,
	peer *net.UDPAddr,
	relayConn net.PacketConn,
	sessionID []byte,
	streamID byte,
	v1 bool,
	cert *tls.Certificate,
) error {
	c1, c2 := connutil.AsyncPacketPipe()
	defer c1.Close()
	defer c2.Close()

	sCtx, sCancel := context.WithCancel(ctx)
	defer sCancel()
	wg := sync.WaitGroup{}
	wg.Add(2)
	context.AfterFunc(sCtx, func() {
		_ = relayConn.SetDeadline(time.Now())
		_ = c1.Close()
		_ = c2.Close()
	})

	go func() {
		defer wg.Done()
		defer sCancel()
		buf := make([]byte, wgPacketBuffMax)
		for {
			n, _, err := c2.ReadFrom(buf)
			if err != nil {
				return
			}
			if _, err := relayConn.WriteTo(buf[:n], peer); err != nil {
				log.Printf("[STREAM %d] relay TX error: %v", s.id, err)
				return
			}
		}
	}()

	go func() {
		defer wg.Done()
		defer sCancel()
		buf := make([]byte, wgPacketBuffMax)
		for {
			n, from, err := relayConn.ReadFrom(buf)
			if err != nil {
				return
			}
			if from.String() != peer.String() {
				continue
			}
			if _, err := c2.WriteTo(buf[:n], peer); err != nil {
				log.Printf("[STREAM %d] relay RX error: %v", s.id, err)
				return
			}
		}
	}()

	if cert == nil {
		certificate, err := selfsign.GenerateSelfSigned()
		if err != nil {
			return fmt.Errorf("DTLS certificate: %w", err)
		}
		cert = &certificate
	}

	setBridgePhaseDetail(PhaseDtls, fmt.Sprintf("DTLS handshake с %s (stream %d)", peer, streamID))
	dtlsConn, err := dtls.Client(c1, peer, &dtls.Config{
		Certificates:          []tls.Certificate{*cert},
		InsecureSkipVerify:    true,
		ExtendedMasterSecret:  dtls.RequireExtendedMasterSecret,
		CipherSuites:          []dtls.CipherSuiteID{dtls.TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256},
		ConnectionIDGenerator: dtls.OnlySendCIDGenerator(),
	})
	if err != nil {
		return fmt.Errorf("failed to create DTLS client: %w", err)
	}
	defer dtlsConn.Close()

	handshakeCtx, handshakeCancel := context.WithTimeout(sCtx, 120*time.Second)
	defer handshakeCancel()
	if err := dtlsConn.HandshakeContext(handshakeCtx); err != nil {
		setBridgeActivity(fmt.Sprintf("DTLS к %s не удался: %s", peer, err))
		return fmt.Errorf("failed to connect DTLS: %w", err)
	}

	if !v1 {
		dtlsConn.SetWriteDeadline(time.Now().Add(5 * time.Second))
		idBuf := make([]byte, 17)
		copy(idBuf[:16], sessionID)
		idBuf[16] = streamID
		if _, err := dtlsConn.Write(idBuf); err != nil {
			return fmt.Errorf("failed to send session ID: %w", err)
		}
		dtlsConn.SetWriteDeadline(time.Time{})
		log.Printf("[STREAM %d] DTLS established, session handshake sent", s.id)
	} else {
		log.Printf("[STREAM %d] DTLS established (v1)", s.id)
	}

	wg.Add(2)
	go func() {
		defer wg.Done()
		defer sCancel()
		for {
			select {
			case <-sCtx.Done():
				return
			case b := <-s.in:
				noteWgToTurn(len(b))
				_, err := dtlsConn.Write(b)
				wgPacketPool.Put(b[:cap(b)])
				if err != nil {
					log.Printf("[STREAM %d] DTLS TX error: %v", s.id, err)
					return
				}
			}
		}
	}()

	go func() {
		defer wg.Done()
		defer sCancel()
		buf := make([]byte, wgPacketBuffMax)
		for {
			n, err := dtlsConn.Read(buf)
			if err != nil {
				if sCtx.Err() != nil {
					return
				}
				log.Printf("[STREAM %d] DTLS RX error: %v", s.id, err)
				return
			}
			noteWgFromTurn(n, buf)
			addr := s.peer.Load()
			if addr == nil {
				continue
			}
			if _, err := listenConn.WriteTo(buf[:n], *addr); err != nil {
				log.Printf("[STREAM %d] DTLS RX write error: %v", s.id, err)
				return
			}
			noteWgToClient(n, buf)
		}
	}()

	s.ready.Store(true)
	markWgStreamRelayReady(s.id)
	wg.Wait()
	return sCtx.Err()
}

func generateSharedDTLSCert() (*tls.Certificate, error) {
	certificate, err := selfsign.GenerateSelfSigned()
	if err != nil {
		return nil, err
	}
	return &certificate, nil
}
