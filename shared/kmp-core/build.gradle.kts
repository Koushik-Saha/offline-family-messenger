plugins { kotlin("multiplatform") version "2.0.21" }
kotlin {
    androidTarget()
    iosArm64(); iosSimulatorArm64()
    sourceSets { commonTest.dependencies { implementation(kotlin("test")) } }
}
