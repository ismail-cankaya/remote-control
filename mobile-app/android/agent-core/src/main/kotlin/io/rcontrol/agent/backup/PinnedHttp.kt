package io.rcontrol.agent.backup

import io.rcontrol.agent.audio.PinnedTrust
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLConnection
import java.net.URLEncoder
import java.security.SecureRandom
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext

/** Bilgisayarın `/files` uçlarına, parmak izine sabitlenmiş ve eşleştirme token'lı istekler. */
class PinnedHttp(
    private val target: BackupTarget,
    private val address: Pair<String, Int>,
    private val connect: (URL) -> URLConnection = URL::openConnection,
) {
    private val sockets = SSLContext.getInstance("TLS")
        .apply { init(null, arrayOf(PinnedTrust(target.fingerprint)), SecureRandom()) }.socketFactory

    fun request(method: String, endpoint: String, vararg query: Pair<String, String>): HttpURLConnection {
        val q = query.joinToString("&") { (k, v) -> "$k=${URLEncoder.encode(v, "UTF-8")}" }
        val c = connect(URL("https", address.first, address.second, "$endpoint?$q")) as HttpsURLConnection
        c.sslSocketFactory = sockets
        c.setHostnameVerifier { _, _ -> true } // kimlik parmak iziyle doğrulanır
        c.requestMethod = method
        c.connectTimeout = 5_000
        c.readTimeout = 30_000
        c.instanceFollowRedirects = false
        c.useCaches = false
        c.setRequestProperty("Authorization", "Bearer ${target.token}")
        return c
    }
}
