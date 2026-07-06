package vkturnproxy

func dnsLog(format string, args ...interface{}) {
	bridgeDebugLog("[DNS] "+format, args...)
}
