import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

android {
    namespace = "com.example.mobile_application"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlin {
        compilerOptions {
            jvmTarget.set(JvmTarget.JVM_11)
        }
    }

    defaultConfig {
        applicationId = "com.zhini.mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

                signingConfigs {
    create("release") {
        if (!keystorePropertiesFile.exists()) {
            throw GradleException("key.properties not found at: ${keystorePropertiesFile.absolutePath}")
        }
        fun prop(name: String): String =
            keystoreProperties.getProperty(name)
                ?: throw GradleException("Missing '$name' in key.properties")

        keyAlias = prop("keyAlias")
        keyPassword = prop("keyPassword")
        storePassword = prop("storePassword")
        storeFile = file(prop("storeFile"))
    }
}

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Import the Firebase BoM (manages compatible versions of all Firebase libraries)
    implementation(platform("com.google.firebase:firebase-bom:34.15.0"))

    // Firebase Authentication (Phone OTP login ku idhu venum)
    implementation("com.google.firebase:firebase-auth")

    // Firebase Analytics (project la Analytics on pannirukom, so idhum venum)
    implementation("com.google.firebase:firebase-analytics")

    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}