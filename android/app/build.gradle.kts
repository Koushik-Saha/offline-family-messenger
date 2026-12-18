// Skeleton — versions to pin when Android build starts (ROADMAP Phase 3)
plugins { id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose") }
android { namespace = "com.familycircle.app"; compileSdk = 35
    defaultConfig { applicationId = "com.familycircle.app"; minSdk = 26; targetSdk = 35; versionCode = 1; versionName = "0.1.0" }
    buildFeatures { compose = true } }
dependencies { implementation(project(":shared:kmp-core")) }
