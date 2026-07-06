//go:build android

package vkturnproxy

/*
#cgo LDFLAGS: -Wl,-z,max-page-size=16384 ${SRCDIR}/.build/libjni_bridge.a -llog -landroid

#include <stdlib.h>

extern const char* getNetworkDnsServers(long long network_handle);
extern int vkProtectSocket(int fd);
extern void notifyStatusChanged(void);
*/
import "C"
import (
	"strings"
	"syscall"
	"unsafe"
)

func initAndroidDNS(networkHandle int64) {
	if networkHandle == 0 {
		return
	}
	dnsStr := C.getNetworkDnsServers(C.longlong(networkHandle))
	if dnsStr == nil {
		return
	}
	dnsGo := C.GoString(dnsStr)
	C.free(unsafe.Pointer(dnsStr))
	servers := strings.Split(dnsGo, ",")
	InitSystemDns(servers)
}

func protectControl(network, address string, c syscall.RawConn) error {
	return c.Control(func(fd uintptr) {
		C.vkProtectSocket(C.int(fd))
	})
}

func pushStatusToAndroid() {
	C.notifyStatusChanged()
}
