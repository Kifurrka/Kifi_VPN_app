//go:build !android

package vkturnproxy

func initAndroidDNS(networkHandle int64) {
	_ = networkHandle
}
