package vkturnproxy

import (
	"context"
	"errors"
	"net"
	"time"
)

// hubTransportBatchSize is how many consecutive transport packets (0x04) are
// sent on one TURN stream before switching. Small enough for parallel streams
// to stay hot; large enough to preserve packet order for replay protection.
const hubTransportBatchSize = 16

const (
	hubIngressEnqueueTimeout = 250 * time.Millisecond
	hubHandshakeWaitTimeout  = 3 * time.Second
)

// WireGuard message types (first byte).
const (
	wgTypeHandshakeInitiation = 1
	wgTypeHandshakeResponse   = 2
	wgTypeCookieReply         = 3
	wgTypeTransportData       = 4
)

func isWgHandshakePacket(pkt []byte) bool {
	if len(pkt) == 0 {
		return false
	}
	t := pkt[0]
	return t >= wgTypeHandshakeInitiation && t <= wgTypeCookieReply
}

func isWgTransportPacket(pkt []byte) bool {
	return len(pkt) > 0 && pkt[0] == wgTypeTransportData
}

// hubIngressBalancer routes handshake traffic to stream 0 and load-balances
// transport data with soft packet batching across ready streams.
type hubIngressBalancer struct {
	curIdx      int
	batchRemain int
}

func (b *hubIngressBalancer) pick(streams []*wgStream, pkt []byte) *wgStream {
	n := len(streams)
	if n == 0 {
		return nil
	}

	if isWgHandshakePacket(pkt) {
		if streams[0] != nil && streams[0].ready.Load() {
			return streams[0]
		}
		return nil
	}

	for attempt := 0; attempt < n; attempt++ {
		if b.batchRemain <= 0 {
			s, idx := nextReadyStream(streams, (b.curIdx+1)%n)
			if s == nil {
				return nil
			}
			b.curIdx = idx
			b.batchRemain = hubTransportBatchSize
		}

		s := streams[b.curIdx]
		if s != nil && s.ready.Load() {
			b.batchRemain--
			return s
		}
		b.batchRemain = 0
	}
	return nil
}

func nextReadyStream(streams []*wgStream, start int) (*wgStream, int) {
	n := len(streams)
	for i := 0; i < n; i++ {
		idx := (start + i) % n
		if streams[idx] != nil && streams[idx].ready.Load() {
			return streams[idx], idx
		}
	}
	return nil, start
}

func hubWaitStream0Ready(streams []*wgStream) *wgStream {
	if len(streams) == 0 || streams[0] == nil {
		return nil
	}
	deadline := time.Now().Add(hubHandshakeWaitTimeout)
	for time.Now().Before(deadline) {
		if streams[0].ready.Load() {
			return streams[0]
		}
		time.Sleep(10 * time.Millisecond)
	}
	return nil
}

func hubEnqueuePacket(s *wgStream, pkt []byte, poolBuf []byte) {
	select {
	case s.in <- pkt:
	case <-time.After(hubIngressEnqueueTimeout):
		bridgeDebugLog("[HUB] stream %d queue full (%d B dropped after wait)", s.id, len(pkt))
		wgPacketPool.Put(poolBuf[:cap(poolBuf)])
	}
}

// startHubIngress reads WireGuard packets from the single hub UDP port (:9000)
// and distributes them across ready TURN streams using soft batch splitting.
func startHubIngress(ctx context.Context, streams []*wgStream, listenConn net.PacketConn) {
	go func() {
		var balancer hubIngressBalancer
		for {
			if ctx.Err() != nil {
				return
			}
			b := wgPacketPool.Get().([]byte)[:wgPacketBuffMax]
			nRead, addr, err := listenConn.ReadFrom(b)
			if err != nil {
				wgPacketPool.Put(b[:cap(b)])
				if ctx.Err() != nil || errors.Is(err, net.ErrClosed) {
					return
				}
				bridgeDebugLog("[HUB] ingress read error: %v (retrying)", err)
				select {
				case <-ctx.Done():
					return
				case <-time.After(50 * time.Millisecond):
				}
				continue
			}
			noteWgFromClient(nRead, b)

			pkt := b[:nRead]
			s := balancer.pick(streams, pkt)
			if s == nil && isWgHandshakePacket(pkt) {
				s = hubWaitStream0Ready(streams)
			}
			if s == nil {
				wgPacketPool.Put(b[:cap(b)])
				continue
			}

			returnAddr := addr
			s.peer.Store(&returnAddr)
			hubEnqueuePacket(s, pkt, b)
		}
	}()
}
