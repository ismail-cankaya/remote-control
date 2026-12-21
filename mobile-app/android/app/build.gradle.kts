import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Sürüm imzası (ADR-0033): anahtar deposu repo dışında; ayarlar git'e girmeyen key.properties'te
// (şablon: key.properties.example). Dosya yoksa release derlemesi anlaşılır hatayla durur.
val keyPropsFile = rootProject.file("key.properties")
val keyProps = Properties().apply {
    if (keyPropsFile.exists()) keyPropsFile.inputStream().use { load(it) }
}

fun keyProp(name: String): String =
    keyProps.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("key.properties içinde '$name' eksik (bkz. key.properties.example)")

android {
    namespace = "io.rcontrol.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.rcontrol.mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyPropsFile.exists()) {
            create("release") {
                storeFile = file(keyProp("storeFile").replace("~", System.getProperty("user.home")))
                storePassword = keyProp("storePassword")
                keyAlias = keyProp("keyAlias")
                keyPassword = keyProp("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Hata ayıklama anahtarına sessizce düşülmez: anahtar yoksa aşağıdaki denetim durdurur.
            signingConfig = signingConfigs.findByName("release")
            // R8 küçültmesi kapalı: Netty/Ktor (ajan çekirdeği) ve WebRTC yansıma ve JNI kullanır;
            // isteğe bağlı sınıflar (HTTP/3, tcnative) eksik diye derleme durur, kurallarla açmak
            // çalışma anında kırılma riski taşır. Kişisel dağıtımda boyut farkı önemsiz.
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

android {
    packaging {
        resources {
            // Netty/Ktor jar'larındaki çakışan meta dosyaları (ajan çekirdeği, Faz 4).
            excludes += setOf("META-INF/INDEX.LIST", "META-INF/io.netty.versions.properties")
        }
    }
}

gradle.taskGraph.whenReady {
    val release = allTasks.any { it.project == project && it.name.contains("Release") }
    if (release && !keyPropsFile.exists()) {
        throw GradleException(
            "Sürüm APK'sı imzalanamıyor: mobile-app/android/key.properties yok. " +
                "Anahtarı üretip key.properties.example'ı kopyalayın (docs/user-guide.md, ADR-0033).",
        )
    }
}

dependencies {
    implementation(project(":agent-core"))
    // Ekran yayını (ADR-0030 §3): flutter_webrtc 1.8.0 ile aynı koordinat ve sürüm — tek libwebrtc
    // kopyası. flutter_webrtc güncellenirse bu sürüm de birlikte güncellenir.
    implementation("io.github.webrtc-sdk:android:150.7871.10")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
