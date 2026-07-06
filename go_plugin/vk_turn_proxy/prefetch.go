package vkturnproxy

import (
	"context"
	"fmt"
	"sync"

	"github.com/bschaatsbergen/dnsdialer"
)

var (
	prefetchMu         sync.Mutex
	prefetchCond       = sync.NewCond(&prefetchMu)
	prefetchDone       bool
	prefetchInProgress bool
)

func beginPrefetch() {
	prefetchMu.Lock()
	prefetchInProgress = true
	prefetchDone = false
	prefetchMu.Unlock()
}

func endPrefetch() {
	prefetchMu.Lock()
	prefetchInProgress = false
	prefetchDone = true
	prefetchCond.Broadcast()
	prefetchMu.Unlock()
}

func resetPrefetchState() {
	prefetchMu.Lock()
	prefetchInProgress = false
	prefetchDone = false
	prefetchMu.Unlock()
}

func waitForPrefetch(ctx context.Context) error {
	prefetchMu.Lock()
	for prefetchInProgress && !prefetchDone {
		if ctx.Err() != nil {
			prefetchMu.Unlock()
			return ctx.Err()
		}
		prefetchCond.Wait()
	}
	prefetchMu.Unlock()
	if ctx.Err() != nil {
		return ctx.Err()
	}
	return nil
}

func prefetchCredentialGroups(ctx context.Context, link string, streamCount int, dialer *dnsdialer.Dialer) error {
	groups := (streamCount + streamsPerCache - 1) / streamsPerCache
	beginPrefetch()
	defer endPrefetch()

	for g := 0; g < groups; g++ {
		streamID := g * streamsPerCache
		setBridgePhaseDetail(PhaseVkAuth, fmt.Sprintf("Prefetch credentials cache %d/%d (stream %d)", g+1, groups, streamID))
		fetchMu.Lock()
		err := fetchAndCacheVkCreds(ctx, link, streamID, dialer)
		fetchMu.Unlock()
		if err != nil {
			return fmt.Errorf("prefetch cache %d: %w", g, err)
		}
	}
	return nil
}
