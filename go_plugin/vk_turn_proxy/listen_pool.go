package vkturnproxy

import (
	"fmt"
	"log"
	"net"
	"strconv"
	"time"
)

// waitForListenPool binds UDP on basePort..basePort+count-1.
// Retries the same port range on EADDRINUSE (post-stop release race) — never
// falls back to alternate ports (sing-box WG ports must match).
func waitForListenPool(basePort, count int) ([]net.PacketConn, string, error) {
	if count <= 0 {
		return nil, "", fmt.Errorf("listen pool count must be positive")
	}

	const maxAttempts = listenPoolBindRetries
	const retryDelay = listenPoolRetryDelay
	var lastErr error

	for attempt := 0; attempt < maxAttempts; attempt++ {
		conns, rangeAddr, err := tryListenPoolOnce(basePort, count)
		if err == nil {
			if attempt > 0 {
				log.Printf("vk-turn-proxy: listen pool bound after %d retries", attempt)
			}
			return conns, rangeAddr, nil
		}
		lastErr = err
		if !isAddrInUse(err) {
			return nil, "", err
		}
		if attempt+1 < maxAttempts {
			log.Printf("vk-turn-proxy: listen pool busy (attempt %d/%d): %v", attempt+1, maxAttempts, err)
			time.Sleep(retryDelay)
		}
	}
	return nil, "", fmt.Errorf("listen pool not available after %d attempts: %w", maxAttempts, lastErr)
}

func tryListenPoolOnce(basePort, count int) ([]net.PacketConn, string, error) {
	host := "127.0.0.1"
	conns := make([]net.PacketConn, 0, count)
	for i := 0; i < count; i++ {
		port := basePort + i
		addr := net.JoinHostPort(host, strconv.Itoa(port))
		conn, err := listenUDPRelay(addr)
		if err != nil {
			for _, c := range conns {
				_ = c.Close()
			}
			if isAddrInUse(err) {
				return nil, "", fmt.Errorf("port %d busy (stop other apps using 127.0.0.1:%d, e.g. com.wgturn.android): %w", port, port, err)
			}
			return nil, "", fmt.Errorf("failed to listen on %s: %w", addr, err)
		}
		conns = append(conns, conn)
	}
	rangeAddr := fmt.Sprintf("%s:%d-%d", host, basePort, basePort+count-1)
	return conns, rangeAddr, nil
}

func parseListenBasePort(addr string) int {
	if addr == "" {
		return 9000
	}
	_, portStr, err := net.SplitHostPort(addr)
	if err != nil {
		return 9000
	}
	port, err := strconv.Atoi(portStr)
	if err != nil || port <= 0 {
		return 9000
	}
	return port
}
