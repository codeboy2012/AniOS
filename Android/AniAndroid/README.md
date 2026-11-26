# Ani for Android

Open this folder in Android Studio and let it install the Android SDK components requested by Gradle. The app uses Android WebView to open Ani.pm, offers a retry page when offline, chooses the site domain from the device's region setting, and blocks the observed `acscdn.com` popup script and Ani's empty full-screen touch layer. It does not switch to another region's domain when the selected site is unavailable.

The project uses JDK 17 or newer, Android Gradle Plugin 9.5.3, and Gradle 9.6.0. The app currently targets Android API 35 and supports API 26 and newer.

The current release is 1.2 (`versionCode` 2). `./gradlew :app:assembleRelease` writes an unsigned `app/build/outputs/apk/release/app-release-unsigned.apk`; signing is not configured in the project.

Before sharing a release, replace `pm.ani.android` with an application ID you own and sign the APK or App Bundle with your own key.
