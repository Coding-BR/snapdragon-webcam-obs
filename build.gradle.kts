buildscript {
    dependencies {
        // Match StreamPack 3.2.1's Kotlin metadata/toolchain.
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.10")
    }
}

plugins {
    id("com.android.application") version "9.2.1" apply false
}
