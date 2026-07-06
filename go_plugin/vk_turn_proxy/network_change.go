package vkturnproxy

// NotifyNetworkChange clears DNS/credential caches after a physical network change.
// Mirrors wireguard-turn-android wgNotifyNetworkChange().
func NotifyNetworkChange() {
	ClearDNSCache()
	invalidateAllCredentialsCaches()
}

func invalidateAllCredentialsCaches() {
	credentialsStore.mu.Lock()
	defer credentialsStore.mu.Unlock()
	for streamID, cache := range credentialsStore.caches {
		cache.invalidate(streamID)
	}
}
