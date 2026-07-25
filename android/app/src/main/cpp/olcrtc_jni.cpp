// JNI bridge linked into libolcrtc.so.
//
// The olcRTC engine's full lifecycle (Set*/Start/WaitReady/Stop) is driven from
// Dart over FFI on every platform. Android additionally needs the engine's
// WebRTC/ICE sockets to bypass the VPN tunnel, which requires a JNI call into
// VpnService.protect(fd). This file registers that protector with the engine
// via OlcSetProtector, so the olcProtectSocket callback runs for every socket
// the engine opens.
#include <jni.h>
#include <android/log.h>

extern "C" {
// Exported by cmd/olcrtc-cgo (see lifecycle.go). olc_protect_cb is
// `int(*)(int fd)`: non-zero keeps the socket, zero rejects it.
typedef int (*olc_protect_cb)(int fd);
void OlcSetProtector(olc_protect_cb cb);
}

#define LOG_TAG "olcRTC/JNI"
#define LOGW(...) __android_log_print(ANDROID_LOG_WARN, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

static JavaVM *java_vm = nullptr;
static jobject vpn_service_global = nullptr;
static jmethodID protect_method = nullptr;

static JNIEnv *attach_thread(int *attached) {
    JNIEnv *env = nullptr;
    *attached = 0;
    if (!java_vm) return nullptr;
    if (java_vm->GetEnv((void **)&env, JNI_VERSION_1_6) == JNI_EDETACHED) {
        if (java_vm->AttachCurrentThread(&env, nullptr) != 0) {
            return nullptr;
        }
        *attached = 1;
    }
    return env;
}

static void detach_thread(int attached) {
    if (attached && java_vm) {
        java_vm->DetachCurrentThread();
    }
}

// olcProtectSocket is invoked by the Go engine for every socket it opens.
// Returns 1 to keep the socket (protected or no VPN active), 0 to reject.
extern "C" int olcProtectSocket(int fd) {
    if (fd < 0) {
        LOGE("olcProtectSocket: invalid fd=%d", fd);
        return 0;
    }

    int attached = 0;
    JNIEnv *env = attach_thread(&attached);
    if (!env) return 0;

    if (!vpn_service_global || !protect_method) {
        // No VPN active yet: allow the socket unprotected.
        detach_thread(attached);
        return 1;
    }

    jboolean ok = env->CallBooleanMethod(vpn_service_global, protect_method, (jint)fd);
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        ok = JNI_FALSE;
    }
    if (!ok) {
        LOGW("VpnService.protect(fd=%d) returned false", fd);
    }
    detach_thread(attached);
    return ok ? 1 : 0;
}

extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *) {
    java_vm = vm;
    return JNI_VERSION_1_6;
}

// Installs the protector, capturing the running VpnService for protect() calls.
extern "C" JNIEXPORT void JNICALL
Java_com_vpnapp_OlcrtcNative_nativeInstallProtector(JNIEnv *env, jclass, jobject vpn_service) {
    if (vpn_service_global) {
        env->DeleteGlobalRef(vpn_service_global);
        vpn_service_global = nullptr;
        protect_method = nullptr;
    }
    if (!vpn_service) {
        OlcSetProtector(nullptr);
        return;
    }

    vpn_service_global = env->NewGlobalRef(vpn_service);
    jclass cls = env->GetObjectClass(vpn_service_global);
    protect_method = env->GetMethodID(cls, "protect", "(I)Z");
    env->DeleteLocalRef(cls);

    OlcSetProtector(&olcProtectSocket);
}

// Clears the protector and releases the VpnService reference.
extern "C" JNIEXPORT void JNICALL
Java_com_vpnapp_OlcrtcNative_nativeClearProtector(JNIEnv *env, jclass) {
    OlcSetProtector(nullptr);
    if (vpn_service_global) {
        env->DeleteGlobalRef(vpn_service_global);
        vpn_service_global = nullptr;
        protect_method = nullptr;
    }
}
