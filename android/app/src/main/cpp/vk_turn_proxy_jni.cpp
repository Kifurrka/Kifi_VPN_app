#include <jni.h>
#include <android/log.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

extern "C" {
int VkTurnStart(char *vkLink, char *peerAddr, char *sessionIDHex, char *listenAddr,
                char *turnHost, char *turnPort, int streamCount, int useWB, int useUDP,
                int noDTLS, int v1, int manualCaptcha, int debug, long long networkHandle);
void VkTurnStop(void);
void VkTurnNotifyNetworkChange(void);
char *VkTurnGetStatusJSON(void);
char *VkTurnLastError(void);
int VkTurnSubmitCaptchaToken(char *token);
void VkTurnFreeCString(char *s);
}

static JavaVM *java_vm = nullptr;
static jobject vpn_service_global = nullptr;
static jmethodID protect_method = nullptr;
static jmethodID get_system_service_method = nullptr;
static jmethodID get_all_networks_method = nullptr;
static jmethodID get_network_handle_method = nullptr;
static jmethodID bind_socket_method = nullptr;
static jfieldID file_descriptor_descriptor = nullptr;
static jmethodID file_descriptor_init = nullptr;
static jclass connectivity_manager_class_global = nullptr;
static jclass network_class_global = nullptr;
static jclass file_descriptor_class_global = nullptr;
static jclass link_properties_class_global = nullptr;
static jclass inet_address_class_global = nullptr;
static jobject connectivity_manager_instance_global = nullptr;
static jobject current_network_global = nullptr;
static jlong current_network_handle = 0;
static jmethodID get_link_properties_method = nullptr;
static jmethodID get_dns_servers_method = nullptr;
static jmethodID inet_address_get_host_method = nullptr;

static jclass vk_turn_native_class_global = nullptr;
static jmethodID on_status_changed_method = nullptr;

static void update_current_network(JNIEnv *env, jlong handle) {
    if (current_network_global) {
        env->DeleteGlobalRef(current_network_global);
        current_network_global = nullptr;
    }
    current_network_handle = handle;

    if (handle == 0 || !connectivity_manager_instance_global || !get_all_networks_method ||
        !get_network_handle_method) {
        return;
    }

    jobjectArray networks = (jobjectArray)env->CallObjectMethod(
        connectivity_manager_instance_global, get_all_networks_method);
    if (networks) {
        jsize len = env->GetArrayLength(networks);
        for (jsize i = 0; i < len; i++) {
            jobject network_obj = env->GetObjectArrayElement(networks, i);
            if (handle == env->CallLongMethod(network_obj, get_network_handle_method)) {
                current_network_global = env->NewGlobalRef(network_obj);
                env->DeleteLocalRef(network_obj);
                break;
            }
            env->DeleteLocalRef(network_obj);
        }
        env->DeleteLocalRef(networks);
    }
    if (env->ExceptionCheck()) env->ExceptionClear();
}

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

extern "C" int vkProtectSocket(int fd) {
    int attached = 0;
    JNIEnv *env = attach_thread(&attached);
    if (!env) return -1;

    int ret = -1;
    if (fd < 0) {
        __android_log_print(ANDROID_LOG_ERROR, "VkTurnProxy/JNI", "vkProtectSocket: invalid fd=%d", fd);
        detach_thread(attached);
        return -1;
    }

    if (!vpn_service_global || !protect_method) {
        __android_log_print(ANDROID_LOG_WARN, "VkTurnProxy/JNI",
                            "vkProtectSocket(fd=%d): vpn service not set", fd);
        detach_thread(attached);
        return 0;
    }

    if (env->CallBooleanMethod(vpn_service_global, protect_method, (jint)fd)) {
        if (current_network_global && bind_socket_method && file_descriptor_class_global &&
            file_descriptor_init && file_descriptor_descriptor) {
            jobject fd_obj = env->NewObject(file_descriptor_class_global, file_descriptor_init);
            env->SetIntField(fd_obj, file_descriptor_descriptor, fd);
            env->CallVoidMethod(current_network_global, bind_socket_method, fd_obj);
            if (env->ExceptionCheck()) {
                env->ExceptionClear();
            }
            env->DeleteLocalRef(fd_obj);
        }
        ret = 0;
    }

    detach_thread(attached);
    return ret;
}

extern "C" void notifyStatusChanged(void) {
    int attached = 0;
    JNIEnv *env = attach_thread(&attached);
    if (!env || !vk_turn_native_class_global || !on_status_changed_method) {
        detach_thread(attached);
        return;
    }
    env->CallStaticVoidMethod(vk_turn_native_class_global, on_status_changed_method);
    if (env->ExceptionCheck()) env->ExceptionClear();
    detach_thread(attached);
}

extern "C" const char *getNetworkDnsServers(long long network_handle) {
    if (!connectivity_manager_instance_global || !get_link_properties_method ||
        !get_dns_servers_method || !inet_address_get_host_method) {
        return nullptr;
    }

    int attached = 0;
    JNIEnv *env = attach_thread(&attached);
    if (!env) return nullptr;

    const char *result = nullptr;
    jobject target_network = nullptr;
    jobjectArray networks = (jobjectArray)env->CallObjectMethod(
        connectivity_manager_instance_global, get_all_networks_method);
    if (networks) {
        jsize len = env->GetArrayLength(networks);
        for (jsize i = 0; i < len; i++) {
            jobject network_obj = env->GetObjectArrayElement(networks, i);
            if (network_handle == env->CallLongMethod(network_obj, get_network_handle_method)) {
                target_network = network_obj;
                break;
            }
            env->DeleteLocalRef(network_obj);
        }
        env->DeleteLocalRef(networks);
    }

    if (!target_network) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        detach_thread(attached);
        return nullptr;
    }

    jobject link_props = env->CallObjectMethod(connectivity_manager_instance_global,
                                               get_link_properties_method, target_network);
    env->DeleteLocalRef(target_network);
    if (!link_props) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        detach_thread(attached);
        return nullptr;
    }

    jobject dns_list = env->CallObjectMethod(link_props, get_dns_servers_method);
    env->DeleteLocalRef(link_props);
    if (!dns_list) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        detach_thread(attached);
        return nullptr;
    }

    jclass list_class = env->GetObjectClass(dns_list);
    jmethodID size_method = env->GetMethodID(list_class, "size", "()I");
    jmethodID get_method = env->GetMethodID(list_class, "get", "(I)Ljava/lang/Object;");

    jint count = env->CallIntMethod(dns_list, size_method);
    char buf[256] = {0};
    int offset = 0;
    for (jint i = 0; i < count && offset < (int)sizeof(buf) - 16; i++) {
        jobject inet_addr = env->CallObjectMethod(dns_list, get_method, i);
        if (inet_addr) {
            jstring ip_str =
                (jstring)env->CallObjectMethod(inet_addr, inet_address_get_host_method);
            if (ip_str) {
                const char *ip_cstr = env->GetStringUTFChars(ip_str, 0);
                if (offset > 0) buf[offset++] = ',';
                offset += snprintf(buf + offset, sizeof(buf) - offset, "%s", ip_cstr);
                env->ReleaseStringUTFChars(ip_str, ip_cstr);
                env->DeleteLocalRef(ip_str);
            }
            env->DeleteLocalRef(inet_addr);
        }
    }
    env->DeleteLocalRef(list_class);
    env->DeleteLocalRef(dns_list);
    if (offset > 0) result = strdup(buf);

    if (env->ExceptionCheck()) env->ExceptionClear();
    detach_thread(attached);
    return result;
}

extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
    java_vm = vm;
    return JNI_VERSION_1_6;
}

static void init_connectivity_from_context(JNIEnv *env, jobject context, jlong network_handle) {
    if (!context) return;

    if (connectivity_manager_instance_global) {
        env->DeleteGlobalRef(connectivity_manager_instance_global);
        connectivity_manager_instance_global = nullptr;
    }

    jclass context_class = env->GetObjectClass(context);
    jmethodID get_system_service =
        env->GetMethodID(context_class, "getSystemService", "(Ljava/lang/String;)Ljava/lang/Object;");

    if (!connectivity_manager_class_global) {
        jclass cm_class = env->FindClass("android/net/ConnectivityManager");
        connectivity_manager_class_global = (jclass)env->NewGlobalRef(cm_class);
        get_all_networks_method = env->GetMethodID(connectivity_manager_class_global,
                                                   "getAllNetworks", "()[Landroid/net/Network;");
        get_link_properties_method = env->GetMethodID(
            connectivity_manager_class_global, "getLinkProperties",
            "(Landroid/net/Network;)Landroid/net/LinkProperties;");
        env->DeleteLocalRef(cm_class);
    }

    if (!network_class_global) {
        jclass n_class = env->FindClass("android/net/Network");
        network_class_global = (jclass)env->NewGlobalRef(n_class);
        get_network_handle_method = env->GetMethodID(network_class_global, "getNetworkHandle", "()J");
        bind_socket_method = env->GetMethodID(network_class_global, "bindSocket",
                                              "(Ljava/io/FileDescriptor;)V");
        env->DeleteLocalRef(n_class);
    }

    if (!link_properties_class_global) {
        jclass lp_class = env->FindClass("android/net/LinkProperties");
        link_properties_class_global = (jclass)env->NewGlobalRef(lp_class);
        get_dns_servers_method =
            env->GetMethodID(link_properties_class_global, "getDnsServers", "()Ljava/util/List;");
        env->DeleteLocalRef(lp_class);
    }

    if (!inet_address_class_global) {
        jclass ia_class = env->FindClass("java/net/InetAddress");
        inet_address_class_global = (jclass)env->NewGlobalRef(ia_class);
        inet_address_get_host_method =
            env->GetMethodID(inet_address_class_global, "getHostAddress", "()Ljava/lang/String;");
        env->DeleteLocalRef(ia_class);
    }

    if (!file_descriptor_class_global) {
        jclass fd_class = env->FindClass("java/io/FileDescriptor");
        file_descriptor_class_global = (jclass)env->NewGlobalRef(fd_class);
        file_descriptor_init = env->GetMethodID(file_descriptor_class_global, "<init>", "()V");
        file_descriptor_descriptor =
            env->GetFieldID(file_descriptor_class_global, "descriptor", "I");
        env->DeleteLocalRef(fd_class);
    }

    if (!vk_turn_native_class_global) {
        jclass native_class = env->FindClass("com/vpnapp/VkTurnProxyNative");
        vk_turn_native_class_global = (jclass)env->NewGlobalRef(native_class);
        on_status_changed_method =
            env->GetStaticMethodID(vk_turn_native_class_global, "onNativeStatusChanged", "()V");
        env->DeleteLocalRef(native_class);
    }

    jstring cm_service_name = env->NewStringUTF("connectivity");
    jobject cm_obj = env->CallObjectMethod(context, get_system_service, cm_service_name);
    if (cm_obj) {
        connectivity_manager_instance_global = env->NewGlobalRef(cm_obj);
        env->DeleteLocalRef(cm_obj);
    }
    env->DeleteLocalRef(cm_service_name);
    env->DeleteLocalRef(context_class);

    update_current_network(env, network_handle);
}

extern "C" JNIEXPORT void JNICALL
Java_com_vpnapp_VkTurnProxyNative_nativeInitAndroid(JNIEnv *env, jclass, jobject context,
                                                    jlong network_handle) {
    init_connectivity_from_context(env, context, network_handle);
}

extern "C" JNIEXPORT void JNICALL
Java_com_vpnapp_VkTurnProxyNative_nativeSetVpnService(JNIEnv *env, jclass, jobject vpn_service,
                                                    jlong network_handle) {
    if (vpn_service_global) {
        env->DeleteGlobalRef(vpn_service_global);
        vpn_service_global = nullptr;
        protect_method = nullptr;
    }
    if (!vpn_service) return;

    vpn_service_global = env->NewGlobalRef(vpn_service);
    jclass vpn_service_class = env->GetObjectClass(vpn_service_global);
    protect_method = env->GetMethodID(vpn_service_class, "protect", "(I)Z");
    env->DeleteLocalRef(vpn_service_class);

    init_connectivity_from_context(env, vpn_service, network_handle);
}

static char *mut_cstr(const char *s) { return const_cast<char *>(s); }

static jstring cstr_to_jstring(JNIEnv *env, const char *cstr) {
    if (cstr == nullptr) return env->NewStringUTF("");
    return env->NewStringUTF(cstr);
}

static void throw_from_last_error(JNIEnv *env) {
    char *msg = VkTurnLastError();
    jclass ex = env->FindClass("java/lang/RuntimeException");
    if (msg == nullptr || msg[0] == '\0') {
        env->ThrowNew(ex, "native vk turn proxy call failed");
        return;
    }
    env->ThrowNew(ex, msg);
    VkTurnFreeCString(msg);
}

extern "C" {

JNIEXPORT void JNICALL Java_com_vpnapp_VkTurnProxyNative_nativeStart(
    JNIEnv *env, jclass, jstring jVkLink, jstring jPeerAddr, jstring jSessionIDHex,
    jstring jListenAddr, jstring jTurnHost, jstring jTurnPort, jint streamCount, jboolean useWB,
    jboolean useUDP, jboolean noDTLS, jboolean v1, jboolean manualCaptcha, jboolean debug,
    jlong networkHandle) {
    const char *vkLink = env->GetStringUTFChars(jVkLink, nullptr);
    const char *peerAddr = env->GetStringUTFChars(jPeerAddr, nullptr);
    const char *sessionIDHex = env->GetStringUTFChars(jSessionIDHex, nullptr);
    const char *listenAddr = env->GetStringUTFChars(jListenAddr, nullptr);
    const char *turnHost = env->GetStringUTFChars(jTurnHost, nullptr);
    const char *turnPort = env->GetStringUTFChars(jTurnPort, nullptr);

    int rc = VkTurnStart(mut_cstr(vkLink), mut_cstr(peerAddr), mut_cstr(sessionIDHex),
                         mut_cstr(listenAddr), mut_cstr(turnHost), mut_cstr(turnPort), streamCount,
                         useWB ? 1 : 0, useUDP ? 1 : 0, noDTLS ? 1 : 0, v1 ? 1 : 0,
                         manualCaptcha ? 1 : 0, debug ? 1 : 0, (long long)networkHandle);

    env->ReleaseStringUTFChars(jVkLink, vkLink);
    env->ReleaseStringUTFChars(jPeerAddr, peerAddr);
    env->ReleaseStringUTFChars(jSessionIDHex, sessionIDHex);
    env->ReleaseStringUTFChars(jListenAddr, listenAddr);
    env->ReleaseStringUTFChars(jTurnHost, turnHost);
    env->ReleaseStringUTFChars(jTurnPort, turnPort);

    if (rc != 0) throw_from_last_error(env);
}

JNIEXPORT void JNICALL Java_com_vpnapp_VkTurnProxyNative_nativeStop(JNIEnv *, jclass) {
    VkTurnStop();
}

JNIEXPORT void JNICALL Java_com_vpnapp_VkTurnProxyNative_nativeNotifyNetworkChange(JNIEnv *,
                                                                                     jclass) {
    VkTurnNotifyNetworkChange();
}

JNIEXPORT jstring JNICALL Java_com_vpnapp_VkTurnProxyNative_nativeGetStatusJson(JNIEnv *env,
                                                                                jclass) {
    char *json = VkTurnGetStatusJSON();
    jstring result = cstr_to_jstring(env, json);
    VkTurnFreeCString(json);
    return result;
}

JNIEXPORT jboolean JNICALL Java_com_vpnapp_VkTurnProxyNative_nativeSubmitCaptchaToken(
    JNIEnv *env, jclass, jstring jToken) {
    const char *token = env->GetStringUTFChars(jToken, nullptr);
    const int rc = VkTurnSubmitCaptchaToken(mut_cstr(token));
    env->ReleaseStringUTFChars(jToken, token);
    return rc == 0 ? JNI_TRUE : JNI_FALSE;
}

}  // extern "C"
