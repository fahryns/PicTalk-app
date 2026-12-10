plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.pictalk.pictalk"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.pictalk.pictalk"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Sign with the debug key so `flutter run --release` works out of
            // the box. Replace with a real signingConfig before publishing.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// Firebase Messaging 26 registers through the new cloud-messaging client,
// whose `getMinApkVersion()` requires Google Play services 26.12.00. Emulator
// images (and some older phones) still ship 26.11.x, where that path fails
// with SERVICE_VERSION_UPDATE_REQUIRED and no FCM token is ever issued.
// Pinning the previous stable pair keeps push working on both.
configurations.configureEach {
    resolutionStrategy {
        force("com.google.firebase:firebase-messaging:25.0.1")
        force("com.google.android.gms:play-services-cloud-messaging:17.2.0")
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.16.0")
    // Periodic background refresh plus one-shot sync/reaction jobs.
    implementation("androidx.work:work-runtime-ktx:2.10.1")
    // Encrypted storage for the widget's Supabase session tokens.
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}

flutter {
    source = "../.."
}
