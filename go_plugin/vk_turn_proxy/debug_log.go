package vkturnproxy

import "log"

// bridgeDebugLog prints verbose diagnostics only when BridgeConfig.Debug is set.
func bridgeDebugLog(format string, args ...interface{}) {
	if isDebug {
		log.Printf(format, args...)
	}
}
