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

    // Release lint cannot run on this machine's JVM. AGP 9's lint calls
    // List.removeLast(), a Java 21 SequencedCollection method, while Gradle is
    // pinned to JDK 19 in ~/.gradle/gradle.properties (javac 25 cannot compile
    // camera_android_camerax). The result is a NoSuchMethodError crash inside
    // :camera_android_camerax:lintVitalAnalyzeRelease, which the app's
    // lintVitalRelease pulls in. Turning the release gate off skips that whole
    // chain; `flutter analyze` still covers the Dart side. Remove this once
    // Gradle can run on a JDK 21+ that also compiles camerax.
    lint {
        checkReleaseBuilds = false
        abortOnError = false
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

    // Draws the launch window (res/values/styles.xml -> LaunchTheme). It
    // back-ports the Android 12 splash screen to this app's minSdk, and - the
    // reason it is here rather than a plain windowBackground - it hosts the
    // splash as a real view, so the animated DAYCO mark actually animates and
    // MainActivity can cross-fade it into Flutter's first frame.
    implementation("androidx.core:core-splashscreen:1.0.1")
}
