package io.rcontrol.mobile.agent

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.util.Log
import io.rcontrol.agent.discovery.MdnsTxt

/** Ajanı yerel ağda `_rcontrol._tcp` olarak duyurur (Go ajanıyla aynı TXT; ADR-0014). */
class NsdAnnouncer(ctx: Context) {
    private val nsd = ctx.getSystemService(Context.NSD_SERVICE) as NsdManager
    private var listener: NsdManager.RegistrationListener? = null

    fun start(deviceId: String, deviceName: String, fingerprintHex: String, port: Int) {
        stop()
        val info = NsdServiceInfo().apply {
            serviceName = MdnsTxt.instanceName(deviceName)
            serviceType = MdnsTxt.SERVICE_TYPE
            setPort(port)
            for ((k, v) in MdnsTxt.record(deviceId, deviceName, fingerprintHex)) setAttribute(k, v)
        }
        val l = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) = Unit
            override fun onRegistrationFailed(info: NsdServiceInfo, code: Int) {
                Log.w(TAG, "mDNS duyurusu başarısız: $code")
            }
            override fun onServiceUnregistered(info: NsdServiceInfo) = Unit
            override fun onUnregistrationFailed(info: NsdServiceInfo, code: Int) = Unit
        }
        listener = l
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, l)
    }

    fun stop() {
        listener?.let { runCatching { nsd.unregisterService(it) } }
        listener = null
    }

    private companion object {
        const val TAG = "NsdAnnouncer"
    }
}
