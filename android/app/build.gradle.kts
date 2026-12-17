plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.openquran.open_quran_habit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (uses java.time APIs);
        // without this the Android build fails in checkReleaseAarMetadata.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        // AGP lint crashes analyzing google_sign_in_android (CommentDetector
        // NoSuchMethodError); release lint is not a gate for this app.
        checkReleaseBuilds = false
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.openquran.open_quran_habit"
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

    // Release signing from environment (GitHub Actions secrets -> env, see
    // .github/workflows/build-apk.yml). The workflow decodes
    // OPENQURAN_KEYSTORE_BASE64 to a file and exports OPENQURAN_KEYSTORE_FILE
    // plus OPENQURAN_KEYSTORE_PASSWORD / OPENQURAN_KEY_ALIAS /
    // OPENQURAN_KEY_PASSWORD. Without them (local dev, forks, PRs) the
    // release build falls back to debug signing so it still runs.
    // Never commit a keystore or passwords.
    signingConfigs {
        create("release") {
            val ks = System.getenv("OPENQURAN_KEYSTORE_FILE")
            if (!ks.isNullOrBlank()) {
                storeFile = file(ks)
                storePassword = System.getenv("OPENQURAN_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("OPENQURAN_KEY_ALIAS")
                keyPassword = System.getenv("OPENQURAN_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Flutter enables R8 shrinking for release builds. The keep
            // rules in proguard-rules.pro are required for scheduled
            // notifications to survive a reboot/app update; without them
            // the boot receiver crashes in release builds. (The Flutter
            // plugin also picks the file up automatically; naming it here
            // keeps the requirement visible.)
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = if (!System.getenv("OPENQURAN_KEYSTORE_FILE").isNullOrBlank()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
