plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.codingbr.snapdragonweblab"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.codingbr.snapdragonweblab"
        minSdk = 28
        targetSdk = 35
        versionCode = 3
        versionName = "0.3.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation("androidx.media3:media3-exoplayer:1.11.1")
    implementation("androidx.media3:media3-ui:1.11.1")
    // 1.10.x raises minCompileSdk to API 37; keep API 36 build/device support.
    implementation("io.github.thibaultbee.srtdroid:srtdroid-core:1.9.5")
}
