import org.gradle.api.GradleException
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: requires CI-provided android/key.properties or ANDROID_KEYSTORE_* env vars.
// Never falls back to debug or a committed default keystore so in-place APK updates never drift.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.oryvex.oryvexcore"
    compileSdk = 36
    // shared_preferences_android (and newer plugins) need NDK 27; NDKs are backward compatible.
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    val requestedAbis = ((project.findProperty("targetAbis") as String?) ?: "")
        .split(",")
        .map { it.trim() }
        .filter { it.isNotEmpty() }
        .ifEmpty { listOf("arm64-v8a", "armeabi-v7a") }

    defaultConfig {
        applicationId = "com.oryvex.oryvexcore"
        // Fox's gomobile binding is built for API 24; ARMv7 remains supported on older devices.
        minSdk = 24
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Strictly filter native libraries (jniLibs + foxcore.aar + Flutter) to ONLY the target
        // ABI(s) being built. Without this, arm64-v8a / armeabi-v7a APKs bundle the opposite ABI's
        // jniLibs without libflutter.so, causing Android "App not installed" / ABI mismatch failures.
        ndk {
            abiFilters.clear()
            abiFilters.addAll(requestedAbis)
        }
    }

    val envKeystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
    val envStorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
    val envKeyAlias = System.getenv("ANDROID_KEY_ALIAS")
    val envKeyPassword = System.getenv("ANDROID_KEY_PASSWORD")
    val hasEnvSigning = listOf(envKeystorePath, envStorePassword, envKeyAlias, envKeyPassword)
        .all { !it.isNullOrBlank() }

    signingConfigs {
        // CI supplies the permanent release key via android/key.properties or ANDROID_KEYSTORE_* env vars.
        create("release") {
            when {
                keystorePropertiesFile.exists() -> {
                    keyAlias = (keystoreProperties["keyAlias"] as String).trim()
                    keyPassword = (keystoreProperties["keyPassword"] as String).trim()
                    storeFile = file((keystoreProperties["storeFile"] as String).trim())
                    storePassword = (keystoreProperties["storePassword"] as String).trim()
                }
                hasEnvSigning -> {
                    keyAlias = envKeyAlias!!.trim()
                    keyPassword = envKeyPassword!!.trim()
                    storeFile = file(envKeystorePath!!.trim())
                    storePassword = envStorePassword!!.trim()
                }
            }
            enableV1Signing = true
            enableV2Signing = true
            enableV3Signing = true
            enableV4Signing = false
        }
    }

    buildTypes {
        release {
            isDebuggable = false
            isMinifyEnabled = false
            isShrinkResources = false
            signingConfig = if (keystorePropertiesFile.exists() || hasEnvSigning) {
                signingConfigs.getByName("release")
            } else {
                throw GradleException(
                    "Release signing secrets ANDROID_KEYSTORE_* (or android/key.properties) are required. " +
                        "Refusing to fall back to debug or a committed default keystore."
                )
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    sourceSets {
        getByName("main") {
            // Kotlin sources plus the hev-socks5-tunnel Java binding (src/main/java/hev/htproxy).
            java.srcDirs("src/main/java", "src/main/kotlin")
        }
    }

    packaging {
        jniLibs {
            // The core ships as an executable named liboryvexcore_cli.so. Android only lets an
            // app exec files from its extracted native library dir, so keep them extracted.
            useLegacyPackaging = true
            // Keep native libraries intact for the supported ARM64 and ARMv7 builds.
            pickFirsts.add("**/libc++_shared.so")
            keepDebugSymbols.add("**/liboryvexcore_cli.so")
            keepDebugSymbols.add("**/liboryvex_bypass.so")
            keepDebugSymbols.add("**/liblyrebird.so")
            keepDebugSymbols.add("**/liboryvex_astral.so")
            keepDebugSymbols.add("**/libpsiphon_tunnel_core.so")
            keepDebugSymbols.add("**/liboryvex_snispoof.so")
            keepDebugSymbols.add("**/libxray.so")
            keepDebugSymbols.add("**/libhev-socks5-tunnel.so")
        }
    }
}

dependencies {
    implementation("androidx.browser:browser:1.9.0")
    testImplementation("junit:junit:4.13.2")
    // Generated by gomobile from fox/core/mobile in CI and the documented local build.
    implementation(files("libs/foxcore.aar"))
}

flutter {
    source = "../.."
}
