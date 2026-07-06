//go:build !android

package vkturnproxy

import "syscall"

func protectControl(network, address string, c syscall.RawConn) error {
	return nil
}
