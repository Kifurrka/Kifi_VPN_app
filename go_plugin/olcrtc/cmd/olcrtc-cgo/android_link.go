//go:build android

// Links the JNI bridge (android/app/src/main/cpp/olcrtc_jni.cpp) into
// libolcrtc.so on Android. build_olcrtc.sh compiles that cpp into
// .build/libolcrtc_jni.a per ABI before `go build`. --whole-archive keeps the
// exported Java_* JNI entry points, which nothing in Go references directly.
package main

/*
#cgo LDFLAGS: -Wl,-z,max-page-size=16384 -Wl,--whole-archive ${SRCDIR}/.build/libolcrtc_jni.a -Wl,--no-whole-archive -llog -landroid
*/
import "C"
