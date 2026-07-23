import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.cardmaker.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.cardmaker.app"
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

    val signingPropertiesPath = System.getenv("CARDMAKER_KEY_PROPERTIES")
        ?.takeIf { it.isNotBlank() }
        ?: "key.properties"
    val signingPropertiesFile = rootProject.file(signingPropertiesPath)
    val signingPropertyNames = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    val environmentNames = listOf(
        "CARDMAKER_ANDROID_KEYSTORE_PATH",
        "CARDMAKER_ANDROID_KEYSTORE_PASSWORD",
        "CARDMAKER_ANDROID_KEY_ALIAS",
        "CARDMAKER_ANDROID_KEY_PASSWORD",
    )
    val environmentValues = environmentNames.map { System.getenv(it)?.takeIf(String::isNotBlank) }
    val signingValues = when {
        environmentValues.any { it != null } -> {
            if (environmentValues.any { it == null }) {
                throw GradleException("Android release signing is partial. Set CARDMAKER_ANDROID_KEYSTORE_PATH, CARDMAKER_ANDROID_KEYSTORE_PASSWORD, CARDMAKER_ANDROID_KEY_ALIAS, and CARDMAKER_ANDROID_KEY_PASSWORD together.")
            }
            environmentValues
        }
        signingPropertiesFile.exists() -> {
            val properties = Properties().apply {
                signingPropertiesFile.inputStream().use { load(it) }
            }
            val values = signingPropertyNames.map { properties.getProperty(it)?.takeIf(String::isNotBlank) }
            if (values.any { it == null }) {
                throw GradleException("Android release signing in ${signingPropertiesFile.path} is partial. Set storeFile, storePassword, keyAlias, and keyPassword.")
            }
            values
        }
        else -> null
    }

    val releaseSigning = if (signingValues != null) {
        signingConfigs.create("release").apply {
            val keyStorePath = signingValues[0]!!
            storeFile = if (environmentValues.any { it != null }) {
                rootProject.file(keyStorePath)
            } else {
                signingPropertiesFile.parentFile.resolve(keyStorePath)
            }
            storePassword = signingValues[1]
            keyAlias = signingValues[2]
            keyPassword = signingValues[3]
        }
    } else {
        if (System.getenv("CARDMAKER_REQUIRE_RELEASE_SIGNING") == "true") {
            throw GradleException("Release signing is required, but no Android release signing config was provided.")
        }
        logger.warn("No Android release signing config provided; signing the release build with the debug key.")
        signingConfigs.getByName("debug")
    }

    buildTypes {
        release {
            signingConfig = releaseSigning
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
