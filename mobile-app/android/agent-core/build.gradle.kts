// Android ajanının saf Kotlin/JVM çekirdeği (ADR-0024): protokol, eşleştirme,
// yönlendirici, dosya işlemleri ve TLS sunucusu. Android API'si kullanmaz;
// Android'e özgü işler platform arayüzlerinin arkasındadır.
plugins {
    id("org.jetbrains.kotlin.jvm")
    id("org.jetbrains.kotlin.plugin.serialization")
    application
}

// JVM test ajanı (rc_core birlikte çalışma testleri): `:agent-core:installDist` →
// mobile-app/build/agent-core/install/rc-testagent-jvm/.
application {
    mainClass.set("io.rcontrol.agent.testagent.MainKt")
    applicationName = "rc-testagent-jvm"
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

// Ktor sürümü Faz 4 / Task 3'te sabitlendi (en son kararlı: 3.6.2, 2026-11-25).
val ktorVersion = "3.6.2"
val nettyVersion = "4.2.20.Final" // Ktor 3.6.2 ile gelen

dependencies {
    // api: Platform.systemInfo() JsonObject döndürür; uygulama modülü de kullanır.
    api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
    api("io.ktor:ktor-server-netty:$ktorVersion") {
        // Android'de kullanılmayan yerel kütüphaneler ve kodlayıcılar (APK boyutu; HTTP/3 kapalı).
        exclude(group = "io.netty", module = "netty-codec-native-quic")
        exclude(group = "io.netty", module = "netty-transport-native-epoll")
        exclude(group = "io.netty", module = "netty-transport-native-kqueue")
        exclude(group = "io.netty", module = "netty-codec-marshalling")
        exclude(group = "io.netty", module = "netty-codec-protobuf")
        exclude(group = "io.netty", module = "netty-codec-http3")
        exclude(group = "io.netty", module = "netty-codec-classes-quic")
        // Modül adıyla yükleme (EngineMain/HOCON) kullanılmıyor: yansıma ve HOCON gerekmez.
        exclude(group = "org.jetbrains.kotlin", module = "kotlin-reflect")
        exclude(group = "com.typesafe", module = "config")
    }
    // Ktor, yerel taşıma olup olmadığını bu sınıflarla sorar (yerel kütüphaneler hariç tutuldu).
    implementation("io.netty:netty-transport-classes-epoll:$nettyVersion")
    implementation("io.netty:netty-transport-classes-kqueue:$nettyVersion")
    implementation("io.ktor:ktor-server-websockets:$ktorVersion") {
        exclude(group = "org.jetbrains.kotlin", module = "kotlin-reflect")
        exclude(group = "com.typesafe", module = "config")
    }

    // Ana ekran kısayollarının tek istekli WebSocket istemcisi (ADR-0058).
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.11.0")

    testImplementation(platform("org.junit:junit-bom:5.11.4"))
    testImplementation("org.junit.jupiter:junit-jupiter")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.test {
    useJUnitPlatform()
    // Ortak test vektörleri depo kökündeki protocol/ altında.
    systemProperty("rc.vectors", rootDir.resolve("../../protocol/vectors").canonicalPath)
}
