import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/*
 * Release signing (Play upload key). Supply ONE of:
 *  - android/key.properties (git-ignored) with storeFile, storePassword, keyAlias, keyPassword
 *  - environment variables FOCUSNET_KEYSTORE_PATH, FOCUSNET_KEYSTORE_PASSWORD,
 *    FOCUSNET_KEY_ALIAS, FOCUSNET_KEY_PASSWORD (used by CI)
 * See docs/RELEASE_ANDROID.md. Without either, release builds fall back to the
 * debug key so they still build locally; Google Play rejects debug-signed bundles.
 */
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun signingValue(prop: String, env: String): String? =
    keyProps.getProperty(prop)?.takeIf { it.isNotBlank() } ?: System.getenv(env)?.takeIf { it.isNotBlank() }

val releaseStoreFile = signingValue("storeFile", "FOCUSNET_KEYSTORE_PATH")
val hasReleaseSigning = releaseStoreFile != null && file(releaseStoreFile).exists()

android {
    namespace = "io.github.bipulmgr.focusnet"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Final once the first build is uploaded to Play. Change it before then if you want another id.
        applicationId = "io.github.bipulmgr.focusnet"
        // Android 10: VpnService.Builder.setBlocking/setMetered and the per-app VPN APIs FocusNet relies on.
        minSdk = 29
        // Google Play requires API 36 for new apps and updates from 31 Aug 2026.
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = signingValue("storePassword", "FOCUSNET_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "FOCUSNET_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "FOCUSNET_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("FocusNet: no release keystore configured; signing release with the DEBUG key (not uploadable to Play).")
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
