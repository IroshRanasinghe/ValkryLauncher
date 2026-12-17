import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "lk.codezync.car_launcher"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "lk.codezync.car_launcher"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // The app is in English only: leave out the libraries' other languages.
        resourceConfigurations += listOf("en")

        // Google Maps key: "maps.apiKey=..." in android/local.properties, which
        // is never committed. Without it the app shows OpenStreetMap instead.
        val local = Properties().apply {
            val f = rootProject.file("local.properties")
            if (f.exists()) f.inputStream().use { load(it) }
        }
        manifestPlaceholders["mapsApiKey"] = local.getProperty("maps.apiKey", "")
    }

    // Release key, kept outside the project (~/car_launcher_keys). Every
    // version must be signed with it, or units refuse the update. Without
    // the file, release builds fall back to the debug key (for trying out).
    val keyFile = File(System.getProperty("user.home"), "car_launcher_keys/key.properties")
    val releaseKey = Properties().apply { if (keyFile.exists()) keyFile.inputStream().use { load(it) } }
    signingConfigs {
        if (keyFile.exists()) {
            create("release") {
                storeFile = File(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keyFile.exists()) signingConfigs.getByName("release")
                else signingConfigs.getByName("debug")
        }
    }

    // Store the native libraries (the Flutter engine) compressed inside the
    // APK: the download is about half the size; Android unpacks them on install.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // USB serial chips (FTDI, CP210x, PL2303, CH34x, CDC). MIT licence.
    implementation("com.github.mik3y:usb-serial-for-android:3.12.0")
    testImplementation("junit:junit:4.13.2")
}
