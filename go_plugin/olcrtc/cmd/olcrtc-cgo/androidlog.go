//go:build android

// Routes the engine's standard `log` output to Android logcat (tag "olcRTCgo")
// so connection failures (WB auth, room join, ICE) are visible via
// `adb logcat -s olcRTCgo`. Without this, Go's default stderr logger is
// discarded on Android.
package main

/*
#include <android/log.h>
#include <stdlib.h>
static void olc_logcat(const char* m) {
    __android_log_write(ANDROID_LOG_INFO, "olcRTCgo", m);
}
*/
import "C"

import (
	"log"
	"strings"
	"unsafe"
)

type androidLogWriter struct{}

func (androidLogWriter) Write(p []byte) (int, error) {
	msg := strings.TrimRight(string(p), "\n")
	c := C.CString(msg)
	C.olc_logcat(c)
	C.free(unsafe.Pointer(c))
	return len(p), nil
}

func init() {
	log.SetOutput(androidLogWriter{})
}
