import java.io.FileInputStream
import java.util.Properties

// Vaste ondertekensleutel, zodat elke nieuwe APK over de vorige heen installeert
// (en je recepten bewaard blijven). Lokaal en op GitHub staat deze in key.properties,
// die nooit in git komt.
val sleutel = Properties().apply {
    val bestand = rootProject.file("key.properties")
    if (bestand.exists()) FileInputStream(bestand).use { load(it) }
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "nl.ajd1685.receptenapp"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "nl.ajd1685.receptenapp"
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

    signingConfigs {
        create("release") {
            if (!sleutel.isEmpty) {
                storeFile = file(sleutel.getProperty("storeFile"))
                storePassword = sleutel.getProperty("storePassword")
                keyAlias = sleutel.getProperty("keyAlias")
                keyPassword = sleutel.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        val ondertekening = signingConfigs.getByName(if (sleutel.isEmpty) "debug" else "release")
        release {
            signingConfig = ondertekening
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        // Ook testversies via de kabel/wifi met dezelfde sleutel, zodat die
        // elkaar met de APK van GitHub kunnen afwisselen zonder je recepten te wissen.
        debug { signingConfig = ondertekening }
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
