package vkturnproxy

import (
	"sync"
)

var (
	stream0ReadyMu sync.Mutex
	stream0ReadyCh chan struct{}
)

func initStream0Ready() {
	stream0ReadyMu.Lock()
	stream0ReadyCh = make(chan struct{}, 1)
	stream0ReadyMu.Unlock()
}

func signalStream0Ready() {
	stream0ReadyMu.Lock()
	ch := stream0ReadyCh
	stream0ReadyMu.Unlock()
	if ch == nil {
		return
	}
	select {
	case ch <- struct{}{}:
	default:
	}
}

func stream0ReadyChannel() <-chan struct{} {
	stream0ReadyMu.Lock()
	ch := stream0ReadyCh
	stream0ReadyMu.Unlock()
	return ch
}
