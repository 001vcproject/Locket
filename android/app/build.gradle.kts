import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.locket.locket"
    compileSdk = flutter.compileSdkVersion
    // ndkVersion is deliberately not set: the app and its plugins ship
    // no native C/C++ sources, so AGP never needs an NDK and the build
    // works on machines without the large NDK download.

    // Release signing (D-034): android/app/key.properties holds the
    // permanent release keystore details. It is gitignored and only
    // exists on the release builder; without it the debug keys are used.
    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("app/key.properties")
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    }

    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (R-128) uses Java 8+ language
        // APIs on some paths and requires core library desugaring in
        // the app module (the plugin's documented setup step).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.locket.locket"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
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
            // The release build signs with the permanent release keystore
            // when android/app/key.properties exists (GitHub Actions writes
            // it from the LOCKET_KEYSTORE_* secrets, D-034). Local dev
            // builds without key.properties fall back to the debug keys.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    lint {
        // The release build's "lintVital" step analyzes the whole app with
        // the Kotlin K2 engine and died twice on CI with
        // OutOfMemoryError: Metaspace, on runner memory variance, for a
        // fatal-issues-only lint pass. The project's quality gate is
        // `flutter analyze` plus the full `flutter test` suite, and no
        // new Android-side code ships in this release, so the
        // memory-hungry vital-lint step is disabled. Explicit `lint`
        // runs are still possible with `flutter build apk` replaced by
        // a direct `gradlew :app:lintDebug`.
        checkReleaseBuilds = false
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

dependencies {
    // Core library desugaring for flutter_local_notifications (R-128).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Fingerprint unlock (R-024, D-029): the native BiometricPrompt used
    // through the locket/android method channel in MainActivity. No
    // third-party plugin is involved, so the Windows build is unaffected
    // by this Android-only dependency.
    implementation("androidx.biometric:biometric:1.1.0")
}
