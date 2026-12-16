// Android ajanının saf Kotlin/JVM çekirdeği (ADR-0024): protokol, eşleştirme,
// yönlendirici, dosya işlemleri ve TLS sunucusu. Android API'si kullanmaz;
// Android'e özgü işler platform arayüzlerinin arkasındadır.
plugins {
    id("org.jetbrains.kotlin.jvm")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// Android uygulamasıyla aynı bayt kodu hedefi (JDK 17+ ile derlenir; araç zinciri indirilmez).
java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")

    testImplementation(platform("org.junit:junit-bom:5.11.4"))
    testImplementation("org.junit.jupiter:junit-jupiter")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.test {
    useJUnitPlatform()
    // Ortak test vektörleri depo kökündeki protocol/ altında.
    systemProperty("rc.vectors", rootDir.resolve("../../protocol/vectors").canonicalPath)
}
