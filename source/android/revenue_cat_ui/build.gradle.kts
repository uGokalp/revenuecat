plugins {
    id("com.android.library") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.4.10"
}

fun loadVersionsEnv(): Map<String, String> {
    val candidates = listOf(
        rootDir.resolve("../../../versions.env"),
        rootDir.resolve("versions.env"),
    )
    val file = candidates.map { it.normalize() }.firstOrNull { it.isFile }
        ?: error("versions.env not found from ${rootDir}")
    return file.readLines()
        .map { it.trim() }
        .filter { it.isNotEmpty() && !it.startsWith("#") }
        .associate { line ->
            val idx = line.indexOf('=')
            require(idx > 0) { "versions.env: expected KEY=VALUE, got $line" }
            line.substring(0, idx).trim() to line.substring(idx + 1).trim()
        }
}

val versions = loadVersionsEnv()
val godotMavenVersion = versions.getValue("GODOT_MAVEN_VERSION")
val revenueCatAndroidVersion = versions.getValue("REVENUECAT_ANDROID_VERSION")
val revenueCatAndroidUiVersion = versions.getValue("REVENUECAT_ANDROID_UI_VERSION")

android {
    namespace = "com.godotx.revenuecat.ui"
    compileSdk = 35

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }

    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlin {
        compilerOptions {
            jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
        }
    }
}

dependencies {
    compileOnly("org.godotengine:godot:$godotMavenVersion")

    implementation("com.revenuecat.purchases:purchases:$revenueCatAndroidVersion")
    implementation("com.revenuecat.purchases:purchases-ui:$revenueCatAndroidUiVersion")
    implementation("androidx.appcompat:appcompat:1.7.1")
}
