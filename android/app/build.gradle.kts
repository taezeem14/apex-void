import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePath: String? = System.getenv("KEYSTORE_PATH")
val keystorePassword: String? = System.getenv("KEYSTORE_PASSWORD")
val keyAliasEnv: String? = System.getenv("KEY_ALIAS")
val keyPasswordEnv: String? = System.getenv("KEY_PASSWORD")

val hasReleaseSigning =
    !keystorePath.isNullOrBlank() &&
        file(keystorePath).exists() &&
        !keystorePassword.isNullOrBlank() &&
        !keyAliasEnv.isNullOrBlank() &&
        !keyPasswordEnv.isNullOrBlank()

android {
    namespace = "com.apexvoid.game"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.apexvoid.game"
        // Android 9 (API 28) baseline so older phones can install cleanly;
        // Impeller uses OpenGL ES on non-Vulkan / API < 29 devices, and
        // UnsupportedDeviceScreen catches any GPU init failure at runtime.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Only apply abiFilters when NOT building with --split-per-abi; AGP rejects
        // configuring both ndk.abiFilters and splits.abi simultaneously.
        val isSplitPerAbi = project.findProperty("split-per-abi")?.toString()?.toBoolean() == true
        if (!isSplitPerAbi) {
            ndk {
                abiFilters += listOf("arm64-v8a")
            }
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(keystorePath!!)
                storePassword = keystorePassword
                keyAlias = keyAliasEnv
                keyPassword = keyPasswordEnv
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (hasReleaseSigning) {
                    signingConfigs.getByName("release")
                } else {
                    logger.lifecycle(
                        "APEX//VOID: Release signing env vars not configured; falling back to debug signing config for test APK."
                    )
                    signingConfigs.getByName("debug")
                }

            // Keep shrinking/minification off in M0 for maximum reliability with
            // Flutter GPU hooks. Revisit in M7 performance pass.
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}
