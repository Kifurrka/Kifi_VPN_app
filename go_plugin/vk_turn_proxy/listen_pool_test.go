package vkturnproxy

import (
	"testing"
)

func TestWaitForListenPoolBindFailure(t *testing.T) {
	occupied, err := listenUDPRelay("127.0.0.1:9002")
	if err != nil {
		t.Fatalf("setup listen: %v", err)
	}
	defer occupied.Close()

	_, _, err = waitForListenPool(9000, 3)
	if err == nil {
		t.Fatal("expected bind failure when port 9002 is occupied")
	}
	if !isAddrInUse(err) && err.Error() == "" {
		t.Fatalf("expected address-in-use style error, got: %v", err)
	}
}

func TestWaitForListenPoolSuccess(t *testing.T) {
	base := 19000
	count := 3
	conns, rangeAddr, err := waitForListenPool(base, count)
	if err != nil {
		t.Fatalf("waitForListenPool: %v", err)
	}
	defer func() {
		for _, c := range conns {
			_ = c.Close()
		}
	}()
	if len(conns) != count {
		t.Fatalf("got %d conns, want %d", len(conns), count)
	}
	wantRange := "127.0.0.1:19000-19002"
	if rangeAddr != wantRange {
		t.Fatalf("rangeAddr=%q want %q", rangeAddr, wantRange)
	}
}
