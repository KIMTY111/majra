import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val keyProps = Properties()
val keyPropsFile = rootProject.file("key.properties")
if (keyPropsFile.exists()) keyProps.load(FileInputStream(keyPropsFile))

android {
    namespace = "dev.majra.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.majra.app"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Diagnostic variants (v0.1.3): side-by-side installs to bisect the
    // Honor instant-crash. Each is a different Dart entrypoint selected by
    // the workflow's -t flag; each has its own applicationId suffix.
    flavorDimensions += "diag"
    productFlavors {
        create("a") {
            dimension = "diag"
            applicationIdSuffix = ".diaga"
            manifestPlaceholders["appLabel"] = "مجرى A"
        }
        create("b") {
            dimension = "diag"
            applicationIdSuffix = ".diagb"
            manifestPlaceholders["appLabel"] = "مجرى B"
        }
        create("c") {
            dimension = "diag"
            applicationIdSuffix = ".diagc"
            manifestPlaceholders["appLabel"] = "مجرى C"
        }
        create("d") {
            dimension = "diag"
            applicationIdSuffix = ".diagd"
            manifestPlaceholders["appLabel"] = "مجرى D"
        }
        create("e") {
            dimension = "diag"
            manifestPlaceholders["appLabel"] = "مجرى"
        }
    }

    signingConfigs {
        create("release") {
            if (keyPropsFile.exists()) {
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // v0.1.2: R8/shrink disabled. v0.1.1 shipped with R8 on and the
            // app died instantly on a real device; plugin keep-rules were
            // insufficient. Size cost is acceptable until rules are proven
            // on hardware. TODO: re-enable with tested keep rules.
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = if (keyPropsFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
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
