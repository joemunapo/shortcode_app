import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val releaseBuildRequested = gradle.startParameter.taskNames.any {
    val taskName = it.lowercase()
    taskName.contains("release") || taskName == "bundle"
}
if (releaseBuildRequested && !hasReleaseKeystore) {
    throw GradleException(
        "Release signing requires android/key.properties with the Shortcode upload keystore."
    )
}

android {
    namespace = "shortcode.fintraqr.com"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "shortcode.fintraqr.com"
        manifestPlaceholders["shortcodeActivity"] = ".MainActivity"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Local device testing only. Standard Play builds have no SMS permission.
    if (providers.gradleProperty("shortcodePreview").orNull == "true") {
        flavorDimensions += "device"
        productFlavors {
            create("preview") {
                dimension = "device"
                applicationIdSuffix = ".preview"
                manifestPlaceholders["shortcodeActivity"] = ".PreviewActivity"
            }
        }
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
    // FileProvider, for sharing one generated image at a time.
    implementation("androidx.core:core:1.13.1")
}
