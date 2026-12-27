plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

val gecko = "162.0.20261218144139"
val key = System.getenv("TRAEVL_KEYSTORE")

android {
    namespace = "io.github.kryspe.traevl"
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    defaultConfig {
        applicationId = "io.github.kryspe.traevl"
        minSdk = 29
        targetSdk = 37
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    // the engine is large, so every kind of processor gets an APK of its own
    flavorDimensions += "cpu"
    productFlavors {
        create("arm64") { dimension = "cpu" }
        create("arm32") { dimension = "cpu" }
        create("x64") { dimension = "cpu" }
    }
    signingConfigs {
        if (key != null) create("ours") {
            storeFile = file(key)
            storePassword = System.getenv("TRAEVL_KEYSTORE_PASSWORD")
            keyAlias = "traevl"
            keyPassword = System.getenv("TRAEVL_KEYSTORE_PASSWORD")
        }
    }
    buildTypes { release { signingConfig = signingConfigs.findByName("ours") } }
    buildFeatures { compose = true; buildConfig = true }
    // the usual pattern leaves out folders that begin with _, and uBlock Origin keeps its words in _locales
    androidResources { ignoreAssetsPattern = "!.svn:!.git:!.DS_Store:!*~" }
    packaging { jniLibs { useLegacyPackaging = true } }   // compressed: the download is half as large
}

dependencies {
    "arm64Implementation"("org.mozilla.geckoview:geckoview-arm64-v8a:$gecko")
    "arm32Implementation"("org.mozilla.geckoview:geckoview-armeabi-v7a:$gecko")
    "x64Implementation"("org.mozilla.geckoview:geckoview-x86_64:$gecko")
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.13.1")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.4.1")
}
