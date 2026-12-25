import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.Key;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.security.PrivateKey;
import java.security.PublicKey;
import java.security.Signature;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Properties;

/**
 * Sürüm bildirimini (update.json) sürüm APK'sının anahtarıyla imzalar (ADR-0094). Ayrı bir anahtar
 * üretmez: mobile-app/android/key.properties'teki deponun aynısını okur. Parolalar yalnız o dosyadan
 * okunur; komut satırına ya da çıktıya yazılmaz.
 *
 *   java ReleaseTool.java public-key <key.properties>
 *   java ReleaseTool.java manifest <key.properties> <sürüm> <kurulum.exe> <apk> <notlar.tr> <notlar.en> <çıktı>
 */
public class ReleaseTool {
    public static void main(String[] a) throws Exception {
        if (a.length == 2 && a[0].equals("public-key")) {
            System.out.println(Base64.getEncoder().encodeToString(publicKey(a[1]).getEncoded()));
        } else if (a.length == 8 && a[0].equals("manifest")) {
            write(a);
        } else {
            System.err.println("kullanım: public-key <key.properties> | manifest <key.properties> <sürüm> <exe> <apk> <notlar.tr> <notlar.en> <çıktı>");
            System.exit(2);
        }
    }

    private static void write(String[] a) throws Exception {
        String version = a[2];
        if (!version.matches("\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}")) throw new IOException("sürüm bozuk: " + version);
        String manifest = "{\"app\":\"remote-control\",\"version\":\"" + version + "\""
                + ",\"windows\":" + file(a[3]) + ",\"android\":" + file(a[4])
                + ",\"notes\":{\"tr\":" + quote(text(a[5])) + ",\"en\":" + quote(text(a[6])) + "}}";
        Signature s = Signature.getInstance("SHA256withRSA");
        s.initSign((PrivateKey) key(a[1]));
        s.update(manifest.getBytes(StandardCharsets.UTF_8));
        String signature = Base64.getEncoder().encodeToString(s.sign());
        // Yazmadan önce açık anahtarla denetlenir: yanlış parola ya da depo burada yakalanır.
        s.initVerify(publicKey(a[1]));
        s.update(manifest.getBytes(StandardCharsets.UTF_8));
        if (!s.verify(Base64.getDecoder().decode(signature))) throw new IOException("imza kendi anahtarıyla doğrulanamadı");
        Files.writeString(Path.of(a[7]), "{\"manifest\":" + quote(manifest) + ",\"signature\":\"" + signature + "\"}\n");
    }

    private static String text(String path) throws IOException {
        return Files.readString(Path.of(path)).replace("\r", "").strip();
    }

    private static String file(String path) throws Exception {
        MessageDigest d = MessageDigest.getInstance("SHA-256");
        try (InputStream in = new FileInputStream(path)) {
            byte[] buf = new byte[1 << 16];
            for (int n; (n = in.read(buf)) > 0; ) d.update(buf, 0, n);
        }
        return "{\"size\":" + new File(path).length() + ",\"sha256\":\"" + HexFormat.of().formatHex(d.digest()) + "\"}";
    }

    private static String quote(String s) {
        StringBuilder b = new StringBuilder("\"");
        for (char c : s.toCharArray()) {
            if (c == '"' || c == '\\') b.append('\\').append(c);
            else if (c < 0x20) b.append(String.format("\\u%04x", (int) c));
            else b.append(c);
        }
        return b.append('"').toString();
    }

    private static Properties props(String path) throws IOException {
        Properties p = new Properties();
        try (InputStream in = new FileInputStream(path)) {
            p.load(in);
        }
        return p;
    }

    private static String prop(Properties p, String name) throws IOException {
        String v = p.getProperty(name);
        if (v == null || v.isBlank()) throw new IOException("key.properties içinde '" + name + "' eksik");
        return v;
    }

    private static KeyStore store(Properties p) throws Exception {
        File f = new File(prop(p, "storeFile").replace("~", System.getProperty("user.home")));
        return KeyStore.getInstance(f, prop(p, "storePassword").toCharArray());
    }

    private static Key key(String path) throws Exception {
        Properties p = props(path);
        Key k = store(p).getKey(prop(p, "keyAlias"), prop(p, "keyPassword").toCharArray());
        if (!(k instanceof PrivateKey)) throw new IOException("anahtar bulunamadı: " + prop(p, "keyAlias"));
        return k;
    }

    private static PublicKey publicKey(String path) throws Exception {
        Properties p = props(path);
        var cert = store(p).getCertificate(prop(p, "keyAlias"));
        if (cert == null) throw new IOException("sertifika bulunamadı: " + prop(p, "keyAlias"));
        if (!cert.getPublicKey().getAlgorithm().equals("RSA")) throw new IOException("sürüm anahtarı RSA olmalı (ADR-0033)");
        return cert.getPublicKey();
    }
}
