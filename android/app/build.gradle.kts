plugins {
    id("com.android.application")
    // Flutter plugin must be applied after Android plugin
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.vpnapp"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        compilerOptions {
            jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        }
    }

    defaultConfig {
        applicationId = "com.vpnapp"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
        externalNativeBuild {
            cmake {
                cppFlags += ""
                // Align ELF segments to 16 KB for Android 15+ devices.
                arguments += "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON"
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    packaging {
        jniLibs {
            // Store .so files uncompressed and page-aligned in the APK.
            // Legacy packaging (compression) destroys ELF alignment and causes
            // "ELF alignment check failed" on Android 15+ (16 KB page size devices).
            useLegacyPackaging = false
        }
    }

    buildTypes {
        getByName("debug") {
            isMinifyEnabled = false
            isShrinkResources = false
        }
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

// ndk.abiFilters conflicts with `flutter build apk --split-per-abi`.
val splitPerAbi =
    project.hasProperty("split-per-abi") && project.property("split-per-abi") == "true"
if (!splitPerAbi) {
    android.defaultConfig.ndk.apply {
        abiFilters += listOf("armeabi-v7a", "arm64-v8a", "x86_64")
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")
    implementation("androidx.multidex:multidex:2.0.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    // libcore.aar — vk-turn-proxy uses c-shared libvkturnproxy.so + JNI.
    implementation(fileTree(mapOf("dir" to "../libs", "include" to listOf("libcore.aar"))))
}
