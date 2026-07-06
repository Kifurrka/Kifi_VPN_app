//go:build android

package vkturnproxy

import "syscall"

func listenSocketControl(fd uintptr) {
	_ = syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, syscall.SO_REUSEADDR, 1)
}
