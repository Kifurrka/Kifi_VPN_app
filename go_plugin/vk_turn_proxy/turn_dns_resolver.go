package vkturnproxy

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

// DnsCache stores cached IP addresses.
type DnsCache struct {
	mu  sync.RWMutex
	ips map[string]string
}

const (
	dnsTimeout   = 2 * time.Second
	dohTimeout   = 2 * time.Second
	dotTimeout   = 2 * time.Second
	yandexIP     = "77.88.8.8"
	yandexDomain = "common.dot.dns.yandex.net"
	googleIP     = "8.8.8.8"
	googleDomain = "dns.google"
)

// DNSServerType represents the type of DNS server.
type DNSServerType int

const (
	DNSPlain DNSServerType = iota
	DNSDoH
	DNSDoT
)

// DNSServer represents a DNS server configuration.
type DNSServer struct {
	Type   DNSServerType
	IP     string
	Domain string
}

var dnsServersPredefined = []DNSServer{
	{Type: DNSPlain, IP: yandexIP, Domain: ""},
	{Type: DNSDoH, IP: yandexIP, Domain: yandexDomain},
	{Type: DNSPlain, IP: googleIP, Domain: ""},
	{Type: DNSDoT, IP: yandexIP, Domain: yandexDomain},
	{Type: DNSDoH, IP: googleIP, Domain: googleDomain},
}

var dnsServers []DNSServer

var (
	lastSuccessfulIndex int
	lastSuccessfulMu    sync.RWMutex
)

var hostCache = &DnsCache{
	ips: make(map[string]string),
}

func init() {
	dnsServers = dnsServersPredefined
}

// Resolve resolves DNS name using cache and ordered server list.
func (c *DnsCache) Resolve(ctx context.Context, domain string) (string, error) {
	c.mu.RLock()
	if cached, ok := c.ips[domain]; ok {
		c.mu.RUnlock()
		return cached, nil
	}
	c.mu.RUnlock()

	ip, err := resolveWithOrderedServers(ctx, domain)
	if err != nil {
		return "", err
	}

	c.mu.Lock()
	c.ips[domain] = ip
	c.mu.Unlock()

	return ip, nil
}

func resolveWithOrderedServers(ctx context.Context, domain string) (string, error) {
	lastSuccessfulMu.RLock()
	startIndex := lastSuccessfulIndex
	lastSuccessfulMu.RUnlock()

	for i := 0; i < len(dnsServers); i++ {
		select {
		case <-ctx.Done():
			return "", ctx.Err()
		default:
		}
		idx := (i + startIndex) % len(dnsServers)
		server := dnsServers[idx]
		dnsLog("Trying server %d (%v, %s) for %s", idx, server.Type, server.IP, domain)
		ip, err := resolveAny(ctx, domain, server)
		if err == nil {
			dnsLog("Success with server %d: %s -> %s", idx, domain, ip)
			lastSuccessfulMu.Lock()
			lastSuccessfulIndex = idx
			lastSuccessfulMu.Unlock()
			return ip, nil
		}
		dnsLog("Server %d failed: %v", idx, err)
	}

	return "", fmt.Errorf("all DNS servers failed for %s", domain)
}

func resolveAny(ctx context.Context, domain string, server DNSServer) (string, error) {
	switch server.Type {
	case DNSPlain:
		return resolveUDPWithServer(ctx, domain, server.IP)
	case DNSDoH:
		return resolveDoHWithServer(ctx, domain, server.IP, server.Domain)
	case DNSDoT:
		return resolveDoTWithServer(ctx, domain, server.IP, server.Domain)
	default:
		return "", fmt.Errorf("unknown DNS server type: %v", server.Type)
	}
}

func resolveUDPWithServer(ctx context.Context, domain string, serverIP string) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, dnsTimeout)
	defer cancel()

	query, err := buildDNSQuery(domain)
	if err != nil {
		return "", err
	}

	addr := serverIP + ":53"
	dialer := &net.Dialer{
		Timeout: dnsTimeout,
		Control: protectControl,
	}
	conn, err := dialer.DialContext(ctx, "udp", addr)
	if err != nil {
		return "", fmt.Errorf("failed to dial UDP: %w", err)
	}
	defer conn.Close()

	conn.SetDeadline(time.Now().Add(dnsTimeout))
	if _, err = conn.Write(query); err != nil {
		return "", fmt.Errorf("failed to send DNS query: %w", err)
	}

	response := make([]byte, 512)
	n, err := conn.Read(response)
	if err != nil {
		return "", fmt.Errorf("failed to read DNS response: %w", err)
	}

	return parseDNSResponse(response[:n], domain)
}

func resolveDoHWithServer(ctx context.Context, domain string, serverIP string, serverName string) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, dohTimeout)
	defer cancel()

	query, err := buildDNSQuery(domain)
	if err != nil {
		return "", err
	}

	addr := serverIP + ":443"
	ipURL := "https://" + addr + "/dns-query"
	req, err := http.NewRequestWithContext(ctx, "POST", ipURL, bytes.NewReader(query))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/dns-message")
	req.Header.Set("Accept", "application/dns-message")
	req.Host = serverName

	client := &http.Client{
		Timeout: dohTimeout,
		Transport: &http.Transport{
			DialContext: func(ctx context.Context, network, addr string) (net.Conn, error) {
				return protectAndDial(ctx, network, serverIP+":443")
			},
			TLSClientConfig: &tls.Config{
				ServerName: serverName,
				NextProtos: []string{"h2", "http/1.1"},
			},
			ForceAttemptHTTP2: true,
		},
	}

	resp, err := client.Do(req)
	if err != nil {
		return "", fmt.Errorf("DoH request failed: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("DoH returned status %d", resp.StatusCode)
	}

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}

	return parseDNSResponse(body, domain)
}

func resolveDoTWithServer(ctx context.Context, domain string, serverIP string, serverName string) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, dotTimeout)
	defer cancel()

	query, err := buildDNSQuery(domain)
	if err != nil {
		return "", err
	}

	tlsConfig := &tls.Config{
		ServerName: serverName,
		MinVersion: tls.VersionTLS12,
	}

	tcpConn, err := protectAndDial(ctx, "tcp", serverIP+":853")
	if err != nil {
		return "", fmt.Errorf("failed to connect to DoT server: %w", err)
	}
	defer tcpConn.Close()

	tlsConn := tls.Client(tcpConn, tlsConfig)
	tlsConn.SetDeadline(time.Now().Add(dotTimeout))

	if err = tlsConn.HandshakeContext(ctx); err != nil {
		return "", fmt.Errorf("TLS handshake failed: %w", err)
	}

	lengthPrefix := make([]byte, 2)
	binary.BigEndian.PutUint16(lengthPrefix, uint16(len(query)))

	if _, err = tlsConn.Write(append(lengthPrefix, query...)); err != nil {
		return "", fmt.Errorf("failed to send DoT query: %w", err)
	}

	lengthBuf := make([]byte, 2)
	if _, err = io.ReadFull(tlsConn, lengthBuf); err != nil {
		return "", fmt.Errorf("failed to read DoT response length: %w", err)
	}

	responseLen := binary.BigEndian.Uint16(lengthBuf)
	response := make([]byte, responseLen)
	if _, err = io.ReadFull(tlsConn, response); err != nil {
		return "", fmt.Errorf("failed to read DoT response: %w", err)
	}

	return parseDNSResponse(response, domain)
}

func buildDNSQuery(domain string) ([]byte, error) {
	query := make([]byte, 12)
	binary.BigEndian.PutUint16(query[0:2], uint16(time.Now().UnixNano()&0xFFFF))
	binary.BigEndian.PutUint16(query[2:4], 0x0100)
	binary.BigEndian.PutUint16(query[4:6], 1)

	var nameBuf bytes.Buffer
	parts := strings.Split(strings.TrimSuffix(domain, "."), ".")
	for _, part := range parts {
		nameBuf.WriteByte(byte(len(part)))
		nameBuf.WriteString(part)
	}
	nameBuf.WriteByte(0)
	nameBuf.WriteByte(0)
	nameBuf.WriteByte(1)
	nameBuf.WriteByte(0)
	nameBuf.WriteByte(1)

	return append(query, nameBuf.Bytes()...), nil
}

func parseDNSResponse(response []byte, domain string) (string, error) {
	_ = domain
	if len(response) < 12 {
		return "", fmt.Errorf("DNS response too short")
	}

	flags := binary.BigEndian.Uint16(response[2:4])
	if flags&0x8000 == 0 {
		return "", fmt.Errorf("not a DNS response")
	}

	rcode := flags & 0x000F
	if rcode != 0 {
		return "", fmt.Errorf("DNS error: rcode=%d", rcode)
	}

	ansCount := binary.BigEndian.Uint16(response[6:8])
	if ansCount == 0 {
		return "", fmt.Errorf("no answers in DNS response")
	}

	offset := 12
	for offset < len(response) && response[offset] != 0 {
		labelLen := int(response[offset])
		if labelLen == 0 || labelLen > 63 {
			break
		}
		offset += labelLen + 1
	}
	offset += 5

	for i := 0; i < int(ansCount) && offset < len(response); i++ {
		nameSkipped := false
		for offset < len(response) && response[offset] != 0 {
			labelLen := int(response[offset])
			if labelLen > 63 {
				offset += 2
				nameSkipped = true
				break
			}
			offset += labelLen + 1
		}
		if !nameSkipped && offset < len(response) && response[offset] == 0 {
			offset++
		}
		if offset >= len(response)-10 {
			break
		}

		qtype := binary.BigEndian.Uint16(response[offset : offset+2])
		offset += 2
		offset += 2
		offset += 4
		rdLength := binary.BigEndian.Uint16(response[offset : offset+2])
		offset += 2

		if qtype == 1 && rdLength == 4 && offset+4 <= len(response) {
			ip := fmt.Sprintf("%d.%d.%d.%d",
				response[offset],
				response[offset+1],
				response[offset+2],
				response[offset+3])
			return ip, nil
		}

		offset += int(rdLength)
	}

	return "", fmt.Errorf("no A record found in DNS response")
}

func protectAndDial(ctx context.Context, network, addr string) (net.Conn, error) {
	dialer := &net.Dialer{
		Timeout:   5 * time.Second,
		KeepAlive: 30 * time.Second,
		Control:   protectControl,
	}
	return dialer.DialContext(ctx, network, addr)
}

// ClearDNSCache clears DNS cache and resets last successful server index.
func ClearDNSCache() {
	hostCache.mu.Lock()
	defer hostCache.mu.Unlock()
	hostCache.ips = make(map[string]string)
	lastSuccessfulMu.Lock()
	lastSuccessfulIndex = 0
	lastSuccessfulMu.Unlock()
	dnsLog("Cache cleared")
}

// InitSystemDns prepends system DNS servers to the predefined cascade.
func InitSystemDns(servers []string) {
	var systemDns []DNSServer
	for _, ip := range servers {
		ip = strings.TrimSpace(ip)
		if ip == "" {
			continue
		}
		systemDns = append(systemDns, DNSServer{Type: DNSPlain, IP: ip})
	}
	dnsServers = append(systemDns, dnsServersPredefined...)
	dnsLog("Initialized: %d system + %d predefined = %d total",
		len(systemDns), len(dnsServersPredefined), len(dnsServers))
}

// CustomDialContext resolves host via hostCache then dials with socket protect.
func CustomDialContext(ctx context.Context, network, addr string) (net.Conn, error) {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		host = addr
		port = "443"
	}

	resolvedIP, err := hostCache.Resolve(ctx, host)
	if err != nil {
		return nil, fmt.Errorf("DNS resolution failed for %s: %w", host, err)
	}

	dialer := &net.Dialer{
		Timeout:   20 * time.Second,
		KeepAlive: 30 * time.Second,
		Control:   protectControl,
	}
	return dialer.DialContext(ctx, network, net.JoinHostPort(resolvedIP, port))
}
