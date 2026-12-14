import org.gradle.api.GradleException
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: put a key.properties next to this folder's parent (gui/android/key.properties)
// or let CI write one from secrets. Without it, release APKs are signed with the debug key so
// they still install.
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

    signingConfigs {
        // CI supplies a private release key via key.properties when ANDROID_KEYSTORE_* secrets are set.
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
                enableV4Signing = false
            }
        }
        // Consistent fallback keystore so every build (CI or local) shares the exact same signing
        // certificate when private secrets are not configured, allowing in-place APK updates
        // without "App not installed" signature conflicts.
        create("consistent") {
            keyAlias = "oryvex"
            keyPassword = "oryvex-consistent-key"
            storeFile = file("oryvex-default.jks")
            storePassword = "oryvex-consistent-key"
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
            signingConfig = when {
                keystorePropertiesFile.exists() -> signingConfigs.getByName("release")
                file("oryvex-default.jks").exists() -> signingConfigs.getByName("consistent")
                else -> throw GradleException(
                    "Missing release signing keystore (key.properties or oryvex-default.jks). " +
                        "Refusing to fall back to ephemeral debug keystore so APK updates never fail."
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
            keepDebugSymbols.add("**/liboryvex_aether.so")
            keepDebugSymbols.add("**/libpsiphon_tunnel_core.so")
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
