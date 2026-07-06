package vkturnproxy

import "testing"

func TestIsWgHandshakePacket(t *testing.T) {
	t.Parallel()
	cases := []struct {
		pkt  []byte
		want bool
	}{
		{[]byte{1}, true},
		{[]byte{2}, true},
		{[]byte{3}, true},
		{[]byte{4}, false},
		{[]byte{}, false},
	}
	for _, tc := range cases {
		if got := isWgHandshakePacket(tc.pkt); got != tc.want {
			t.Fatalf("isWgHandshakePacket(%v) = %v, want %v", tc.pkt, got, tc.want)
		}
	}
}

func TestHubIngressBalancerHandshakePinnedToStream0(t *testing.T) {
	t.Parallel()
	streams := make([]*wgStream, 4)
	for i := range streams {
		streams[i] = &wgStream{id: i}
		streams[i].ready.Store(true)
	}
	streams[0].ready.Store(false)

	var b hubIngressBalancer
	if s := b.pick(streams, []byte{wgTypeHandshakeInitiation}); s != nil {
		t.Fatalf("handshake must not route when stream 0 is not ready, got stream %d", s.id)
	}

	streams[0].ready.Store(true)
	if s := b.pick(streams, []byte{wgTypeHandshakeResponse}); s == nil || s.id != 0 {
		t.Fatalf("handshake must use stream 0, got %v", s)
	}
}

func TestHubIngressBalancerSoftBatching(t *testing.T) {
	t.Parallel()
	streams := make([]*wgStream, 3)
	for i := range streams {
		streams[i] = &wgStream{id: i}
		streams[i].ready.Store(true)
	}

	var b hubIngressBalancer
	counts := make([]int, 3)
	transport := []byte{wgTypeTransportData, 0x00}

	for i := 0; i < hubTransportBatchSize*3; i++ {
		s := b.pick(streams, transport)
		if s == nil {
			t.Fatalf("packet %d: no stream selected", i)
		}
		counts[s.id]++
	}

	for _, c := range counts {
		if c != hubTransportBatchSize {
			t.Fatalf("expected %d packets per stream, got %v", hubTransportBatchSize, counts)
		}
	}
}
