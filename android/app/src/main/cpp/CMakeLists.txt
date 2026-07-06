cmake_minimum_required(VERSION 3.22.1)
project(vkturnproxy)

# JNI is linked into libvkturnproxy.so by go_plugin/vk_turn_proxy/build.sh.
# This target only verifies the prebuilt library exists before packaging.

set(VK_TURN_PROXY_LIB_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}")
set(VK_TURN_PROXY_SO "${VK_TURN_PROXY_LIB_DIR}/libvkturnproxy.so")

if(NOT EXISTS "${VK_TURN_PROXY_SO}")
    message(FATAL_ERROR
        "libvkturnproxy.so not found for ${ANDROID_ABI}.\n"
        "Run: cd go_plugin/vk_turn_proxy && ./build.sh")
endif()

add_custom_target(vkturnproxy_prebuilt ALL
    DEPENDS "${VK_TURN_PROXY_SO}"
    COMMENT "Using prebuilt libvkturnproxy.so (Go + JNI) for ${ANDROID_ABI}")
