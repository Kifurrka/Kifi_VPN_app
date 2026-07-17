// SPDX-FileCopyrightText: 2023 The Pion community <https://pion.ly>
// SPDX-License-Identifier: MIT

package vkturnproxy

import (
	"context"
	"log"
	"sync"
	"sync/atomic"
	"time"
)

// getCredsFunc is the signature for credential retrieval functions
type getCredsFunc func(context.Context, string, int) (string, string, string, error)

// TurnCredentials stores cached TURN credentials
type TurnCredentials struct {
	Username   string
	Password   string
	ServerAddr string
	ExpiresAt  time.Time
	Link       string
}

// StreamCredentialsCache holds credentials cache for a single stream
type StreamCredentialsCache struct {
	creds         TurnCredentials
	mutex         sync.RWMutex
	errorCount    atomic.Int32
	lastErrorTime atomic.Int64
}

const (
	credentialLifetime = 10 * time.Minute
	cacheSafetyMargin  = 60 * time.Second
	maxCacheErrors     = 3
	errorWindow        = 10 * time.Second
	// Streams sharing one credentials cache. This is the captcha/relay dial:
	// prefetch does ceil(streamCount/streamsPerCache) VK credential fetches, and
	// each fetch is a potential captcha AND one distinct TURN relay. At 22 streams,
	// 11 => 2 fetches (<=2 captchas, 2 relays) instead of 6 fetches at value 4.
	streamsPerCache    = 11

	// Smart top-up: a stream pinned to a busy relay can keep failing forever
	// (retry hits the same relay). After this many consecutive failures it is
	// reassigned to a fresh credentials group so its next fetch lands on a new
	// relay — captchas are auto-solved now, so an extra fetch is cheap. Capped
	// per stream so a genuinely-dead network can't spawn relays without bound.
	topupFailThreshold = 3
	maxTopupPerStream  = 4
	// Base kept clear of the base group ids (streamID/streamsPerCache).
	topupCacheBase = 100000
)

// streamCacheOverride maps a streamID to a reassigned cache id once its original
// relay proved unusable; getCacheID consults it first.
var streamCacheOverride sync.Map // int -> int
var topupCacheSeq atomic.Int32

// getCacheID returns the shared cache ID for a given stream ID, honouring any
// smart-top-up reassignment.
func getCacheID(streamID int) int {
	if v, ok := streamCacheOverride.Load(streamID); ok {
		return v.(int)
	}
	return streamID / streamsPerCache
}

// reassignStreamToFreshRelay points a persistently-failing stream at a brand-new
// (empty) credentials cache, so its next credential fetch allocates a fresh TURN
// relay instead of retrying the busy one it was pinned to.
func reassignStreamToFreshRelay(streamID int) {
	newID := topupCacheBase + int(topupCacheSeq.Add(1))
	streamCacheOverride.Store(streamID, newID)
}

// credentialsStore manages per-stream credentials caches
var credentialsStore = struct {
	mu     sync.RWMutex
	caches map[int]*StreamCredentialsCache
}{
	caches: make(map[int]*StreamCredentialsCache),
}

// getStreamCache returns or creates a shared cache for the given stream ID
func getStreamCache(streamID int) *StreamCredentialsCache {
	cacheID := getCacheID(streamID)

	// Try read lock first for fast path
	credentialsStore.mu.RLock()
	cache, exists := credentialsStore.caches[cacheID]
	credentialsStore.mu.RUnlock()

	if exists {
		return cache
	}

	// Need to create new cache
	credentialsStore.mu.Lock()
	defer credentialsStore.mu.Unlock()

	// Double-check after acquiring write lock
	if cache, exists = credentialsStore.caches[cacheID]; exists {
		return cache
	}

	cache = &StreamCredentialsCache{}
	credentialsStore.caches[cacheID] = cache
	return cache
}

// invalidate invalidates the credentials cache for this stream
func (c *StreamCredentialsCache) invalidate(streamID int) {
	c.mutex.Lock()
	c.creds = TurnCredentials{}
	c.mutex.Unlock()

	// Reset auth error counter
	c.errorCount.Store(0)
	c.lastErrorTime.Store(0)

	log.Printf("[Auth] Credentials cache invalidated for stream %d", streamID)
}

// fetchMu serializes credential fetching to avoid API rate limiting
var fetchMu sync.Mutex

// fetchFunc is the signature for credential retrieval functions (without cache logic)
type fetchFunc func(ctx context.Context, link string) (string, string, string, error)

// serializeFetch wraps a fetch call with the global fetchMu to avoid API rate limiting
func serializeFetch(ctx context.Context, link string, storeFn fetchFunc) (string, string, string, error) {
	fetchMu.Lock()
	defer fetchMu.Unlock()
	return storeFn(ctx, link)
}

// getCredsCached checks cache before fetching credentials.
// This is the general entry point for credential retrieval with caching.
func getCredsCached(ctx context.Context, link string, streamID int, storeFn fetchFunc) (string, string, string, error) {
	cache := getStreamCache(streamID)
	cacheID := getCacheID(streamID)

	cache.mutex.Lock()
	defer cache.mutex.Unlock()

	// Check cache - another stream may have populated it while waiting
	if cache.creds.Link == link && time.Now().Before(cache.creds.ExpiresAt) {
		expires := time.Until(cache.creds.ExpiresAt)
		log.Printf("[Auth] Using cached credentials (cache=%d, expires in %v)", cacheID, expires)
		return cache.creds.Username, cache.creds.Password, cache.creds.ServerAddr, nil
	}

	log.Printf("[Auth] Cache miss (cache=%d), starting credential fetch...", cacheID)

	// Check context before long fetch
	select {
	case <-ctx.Done():
		return "", "", "", ctx.Err()
	default:
	}

	// Fetch credentials with global mutex to avoid API rate limiting
	user, pass, addr, err := serializeFetch(ctx, link, storeFn)

	if err != nil {
		return "", "", "", err
	}

	// Store in cache
	cache.creds = TurnCredentials{
		Username:   user,
		Password:   pass,
		ServerAddr: addr,
		ExpiresAt:  time.Now().Add(credentialLifetime - cacheSafetyMargin),
		Link:       link,
	}

	log.Printf("[Auth] Success! Credentials cached until %v (cache=%d)", cache.creds.ExpiresAt, cacheID)
	return user, pass, addr, nil
}
