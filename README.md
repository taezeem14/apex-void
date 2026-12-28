# APEX//VOID

A 3D arcade racing game built with Flutter, **Impeller (Vulkan)**, **Flutter GPU**, and **`flutter_scene`**.

## Target Platform

- **Android** (`arm64-v8a`, `minSdk 28` / Android 9+)
- **Orientation**: Landscape only (`sensorLandscape`)
- **Renderer**: Impeller with Vulkan backend + Flutter GPU enabled (`io.flutter.embedding.android.EnableFlutterGPU`)
- **Application ID**: `com.apexvoid.game`

## Stack

- **Flutter SDK**: `3.47.6` (stable)
- **3D Engine**: `flutter_scene: 0.25.1`
- **Math**: `vector_math`
- **Android Toolchain**: Gradle `8.14`, AGP `8.11.1`, Kotlin `2.2.20`, Java `17`

## Milestones

- **M0** — Project scaffold, CI/release pipelines, Vulkan/Flutter GPU Android configuration, and baseline 3D render smoke test
- **M1+** — Track geometry, vehicle physics, input/HUD, visual polish, audio, and performance tuning

## CI & Builds

Android APKs are built in **GitHub Actions** (no local Android builds required):

- **CI (`.github/workflows/ci.yml`)**: Runs on push to `main`, pull requests, and manual `workflow_dispatch`.
  1. Verifies formatting, static analysis, and unit tests (`verify` job).
  2. Builds an `arm64-v8a` release APK (`build-android-m0` job) and uploads it as the `apex-void-m0-arm64-apk` workflow artifact (30-day retention).
  3. Uses release signing when GitHub Secrets are configured; otherwise falls back to debug signing for non-tag test builds with a clear notice in the workflow summary.
- **Release (`.github/workflows/release.yml`)**: Runs on `v*` tag pushes.
  1. Requires release signing secrets to be configured (fails if missing).
  2. Builds a signed `arm64-v8a` release APK, generates SHA-256 checksums, and publishes a GitHub Release.

## Signing Secrets

Configure these repository secrets in **Settings → Secrets and variables → Actions** for signed builds and `v*` releases (never commit keystores to the repo):

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`
