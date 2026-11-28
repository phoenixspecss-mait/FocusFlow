plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    
}

android {
    ndkVersion = "27.0.12077973"
    namespace = "com.example.FocusFlow"
    compileSdk = flutter.compileSdkVersion
    
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        }
        kotlinOptions {
            jvmTarget = "17"
            }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.my_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Use the Firebase-registered FocusFlow certificate for local builds.
    val localDebugKeystore = file("focusflow-debug.keystore")
    if (localDebugKeystore.isFile) {
        val localDebugSigning = signingConfigs.create("focusflowDebug") {
            storeFile = localDebugKeystore
            storeType = "PKCS12"
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        buildTypes.getByName("debug").signingConfig = localDebugSigning
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("focusflowDebug")
                ?: signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
