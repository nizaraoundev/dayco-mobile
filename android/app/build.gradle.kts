plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.dayco_mobile"
    // Resolves to 36 / 24 / 36 from Flutter 3.50.3's FlutterExtension. The
    // flutter.*SdkVersion entries that used to sit in gradle.properties never
    // fed into these: FlutterExtension hardcodes the values, so the properties
    // were dead config and have been removed.
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications schedules with java.time, which needs
        // desugaring to run on the older Android versions this app supports.
        isCoreLibraryDesugaringEnabled = true
        // AGP 9 requires Java 17; the previous Java 11 setting is no longer accepted.
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.dayco_mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
        debug {
            // Keep debug builds as cheap as possible: no shrinking, no crunching.
            isMinifyEnabled = false
            isShrinkResources = false
            isCrunchPngs = false
        }
    }
}

kotlin {
    compilerOptions {
        // Replaces the removed `kotlinOptions { jvmTarget = ... }` block.
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
