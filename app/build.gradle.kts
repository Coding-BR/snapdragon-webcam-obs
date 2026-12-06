plugins {
    id("com.android.application")
}

android {
    namespace = "com.codingbr.snapdragonweblab"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.codingbr.snapdragonweblab"
        minSdk = 28
        targetSdk = 35
        versionCode = 34
        versionName = "0.10.6"
        ndk {
            abiFilters += "arm64-v8a"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

}

dependencies {
    implementation("androidx.media3:media3-exoplayer:1.11.1")
    implementation("androidx.media3:media3-exoplayer-rtsp:1.11.1")
    implementation("androidx.media3:media3-ui:1.11.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    implementation("io.github.thibaultbee.srtdroid:srtdroid-core:1.10.1")
    implementation("io.github.thibaultbee.streampack:streampack-core:3.2.1")
    implementation("io.github.thibaultbee.streampack:streampack-srt:3.2.1")
}
