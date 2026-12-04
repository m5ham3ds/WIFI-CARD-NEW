plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.m5ham3d.wificard"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // A workflow input may override this value for a compatibility-specific APK.
        val configuredMinSdk = providers.gradleProperty("wifiCardMinSdk")
            .orNull
            ?.toIntOrNull()
            ?: flutter.minSdkVersion
        require(configuredMinSdk >= 24) {
            "WiFi Card supports Android 7.0 (API 24) and newer; minSdk must be >= 24."
        }
        // Provisional ID; confirm before the first public release.
        applicationId = "com.m5ham3d.wificard"
        minSdk = configuredMinSdk
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Debug signing is for local packaging only, never for store publication.
            signingConfig = signingConfigs.getByName("debug")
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
