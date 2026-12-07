package com.bipulmgr.focusnet.platform

import android.app.Notification
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.system.StructPollfd
import android.util.Log
import java.io.FileDescriptor

/**
 * Local, serverless per-app firewall.
 *
 * How it blocks: the VPN is built with `addAllowedApplication()` for ONLY
 * the restricted apps. Android routes those apps' traffic (IPv4, IPv6, TCP,
 * UDP, QUIC and DNS, on Wi-Fi and cellular alike) into this tunnel, and the
 * drain loop reads and discards every packet. Nothing is forwarded, nothing
 * is inspected and nothing leaves the device. Every other app is outside the
 * VPN and keeps its normal connection.
 *
 * Fail-safe: if this process dies or the tunnel closes, Android tears down
 * the VPN and every app gets its normal connectivity back.
 */
class FocusVpnService : VpnService() {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var tunnel: ParcelFileDescriptor? = null
    private var drainer: Drainer? = null
    private var screenReceiver: BroadcastReceiver? = null

    // While a session runs, keep the notification listener bound: some
    // phones unbind it silently and restricted apps' notifications then
    // show again (see FocusNotificationFilter.ensureBound).
    private val listenerWatchdog = object : Runnable {
        override fun run() {
            if (!running) return
            if (SessionStore.get(this@FocusVpnService).load()?.notificationManagement == true) {
                FocusNotificationFilter.ensureBound(applicationContext)
            }
            mainHandler.postDelayed(this, LISTENER_CHECK_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        // Re-check expiry whenever the user picks up the phone: alarms may be
        // deferred by Doze when exact alarms are not permitted.
        screenReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                FocusEngine.checkExpiry(applicationContext)
            }
        }.also {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            }
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(it, filter, RECEIVER_NOT_EXPORTED)
            else registerReceiver(it, filter)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                shutdown()
                return START_NOT_STICKY
            }
            // ACTION_APPLY, a sticky restart (null intent) or an always-on
            // VPN start (SERVICE_INTERFACE) all mean "enforce the stored session".
            else -> applyStoredSession()
        }
        return START_STICKY
    }

    /** (Re)builds the tunnel for the stored session, or shuts down when there is nothing to enforce. */
    fun applyStoredSession() {
        val session = SessionStore.get(this).load()
        if (session == null || session.isPaused || session.isExpired(System.currentTimeMillis())) {
            if (session != null && session.isExpired(System.currentTimeMillis())) {
                mainHandler.post { FocusEngine.checkExpiry(applicationContext) }
            }
            shutdown()
            return
        }
        if (prepare(this) != null) {
            fail("vpn_not_authorized", "VPN access was turned off for FocusNet. Allow it again to restrict apps.")
            return
        }

        val builder = Builder()
            .setSession("FocusNet")
            .addAddress(TUN_V4, 32)
            .addAddress(TUN_V6, 128)
            .addRoute("0.0.0.0", 0)
            .addRoute("::", 0)
            // DNS for restricted apps also goes into the tunnel and is dropped.
            .addDnsServer(DNS_V4)
            .addDnsServer(DNS_V6)
            .setBlocking(false)
            .setMtu(MTU)
        builder.setMetered(false)
        FocusEngine.launchIntent(this)?.let { builder.setConfigureIntent(it) }

        val enforced = mutableListOf<String>()
        for (pkg in session.enforcedPackages) {
            if (pkg == packageName) continue // never route ourselves (rule 12)
            try {
                builder.addAllowedApplication(pkg)
                enforced += pkg
            } catch (_: PackageManager.NameNotFoundException) {
                // Uninstalled during the session: skip it, keep the rest blocked.
            }
        }

        // Rule 11: an empty allowed list would capture EVERY app. Never establish it.
        if (enforced.isEmpty()) {
            fail("empty_selection", "None of the selected apps are installed any more, so nothing was restricted.")
            return
        }

        val newTunnel = try {
            builder.establish()
        } catch (e: Exception) {
            Log.w(TAG, "establish failed", e)
            null
        }
        if (newTunnel == null) {
            fail("vpn_establish_failed", "Android refused to start the FocusNet firewall. Another VPN may be set to always-on.")
            return
        }

        // Swap tunnels: the new interface is live before the old one closes,
        // so a reconfiguration never opens a gap for restricted apps.
        val oldTunnel = tunnel
        val oldDrainer = drainer
        tunnel = newTunnel
        drainer = Drainer(newTunnel.fileDescriptor).also { it.start() }
        oldDrainer?.stop()
        runCatching { oldTunnel?.close() }

        enforcedNow = enforced.toList()
        running = true
        FocusEngine.onEnforcementActive(applicationContext, enforced)
        mainHandler.removeCallbacks(listenerWatchdog)
        mainHandler.postDelayed(listenerWatchdog, LISTENER_CHECK_MS)
        RingSilencer.startWatching(applicationContext)
        RingSilencer.sessionStarted(applicationContext)
        promoteToForeground(FocusNotifications.sessionNotification(this, SessionStore.get(this).load() ?: session))
    }

    private fun promoteToForeground(notification: Notification) {
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                // A consented VPN app qualifies for systemExempted (see docs/ANDROID_NOTES.md).
                startForeground(FocusNotifications.ID_SESSION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED)
            } else {
                startForeground(FocusNotifications.ID_SESSION, notification)
            }
        } catch (e: Exception) {
            // The VPN binding already keeps this service alive; fall back to a
            // plain notification so the user still sees status and the stop action.
            Log.w(TAG, "startForeground failed", e)
            FocusNotifications.post(this, FocusNotifications.ID_SESSION, notification)
        }
    }

    fun refreshNotification() {
        val session = SessionStore.get(this).load() ?: return
        if (running) FocusNotifications.post(this, FocusNotifications.ID_SESSION, FocusNotifications.sessionNotification(this, session))
    }

    private fun fail(code: String, message: String) {
        shutdown()
        FocusEngine.onEnforcementFailed(applicationContext, code, message)
    }

    /** Closes the tunnel (restoring normal connectivity) and stops the service. */
    fun shutdown() {
        mainHandler.removeCallbacks(listenerWatchdog)
        RingSilencer.stopWatching(applicationContext)
        RingSilencer.sessionStopped(applicationContext)
        drainer?.stop()
        drainer = null
        runCatching { tunnel?.close() }
        tunnel = null
        val wasRunning = running
        running = false
        enforcedNow = emptyList()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        if (wasRunning) FocusEngine.emit(applicationContext)
    }

    /** Called when the user disconnects us in Settings or another VPN app takes over. */
    override fun onRevoke() {
        shutdown()
        FocusEngine.onVpnRevoked(applicationContext)
        super.onRevoke()
    }

    override fun onDestroy() {
        screenReceiver?.let { runCatching { unregisterReceiver(it) } }
        screenReceiver = null
        drainer?.stop()
        runCatching { tunnel?.close() }
        tunnel = null
        running = false
        enforcedNow = emptyList()
        if (instance === this) instance = null
        super.onDestroy()
    }

    /**
     * Reads and discards packets. Uses poll(2) on the tunnel plus a wake-up
     * pipe, so it sleeps in the kernel until there is traffic (no busy loop)
     * and can be stopped promptly without relying on close() interrupting a
     * blocking read.
     */
    private inner class Drainer(private val tunFd: FileDescriptor) {
        private val wake = Os.pipe()
        private val thread = Thread(::loop, "focusnet-drain")
        @Volatile private var stopped = false
        private var lastExpiryCheck = 0L

        fun start() = thread.start()

        fun stop() {
            if (stopped) return
            stopped = true
            runCatching { Os.write(wake[1], byteArrayOf(1), 0, 1) }
            runCatching { thread.join(1000) }
            runCatching { Os.close(wake[0]) }
            runCatching { Os.close(wake[1]) }
        }

        private fun loop() {
            val buf = ByteArray(MTU)
            val fds = arrayOf(
                StructPollfd().apply { fd = tunFd; events = OsConstants.POLLIN.toShort() },
                StructPollfd().apply { fd = wake[0]; events = OsConstants.POLLIN.toShort() },
            )
            while (!stopped) {
                fds[0].revents = 0
                fds[1].revents = 0
                try {
                    Os.poll(fds, POLL_TIMEOUT_MS)
                } catch (e: ErrnoException) {
                    if (e.errno == OsConstants.EINTR) continue
                    break
                }
                if (stopped || fds[1].revents.toInt() != 0) break
                val rev = fds[0].revents.toInt()
                if (rev and (OsConstants.POLLERR or OsConstants.POLLHUP or OsConstants.POLLNVAL) != 0) break
                if (rev and OsConstants.POLLIN != 0) {
                    // Drain everything queued, then go back to sleep.
                    while (!stopped) {
                        try {
                            if (Os.read(tunFd, buf, 0, buf.size) <= 0) break
                            dropped++
                        } catch (e: ErrnoException) {
                            break // EAGAIN: queue empty
                        }
                    }
                }
                maybeCheckExpiry()
            }
        }

        private fun maybeCheckExpiry() {
            val now = System.currentTimeMillis()
            if (now - lastExpiryCheck < EXPIRY_CHECK_INTERVAL_MS) return
            lastExpiryCheck = now
            val session = SessionStore.get(this@FocusVpnService).load() ?: return
            if (session.isExpired(now)) mainHandler.post { FocusEngine.checkExpiry(applicationContext) }
        }
    }

    companion object {
        private const val TAG = "FocusVpnService"
        const val ACTION_APPLY = "com.bipulmgr.focusnet.action.APPLY"
        const val ACTION_STOP = "com.bipulmgr.focusnet.action.STOP_VPN"

        private const val MTU = 1500
        private const val LISTENER_CHECK_MS = 30_000L
        private const val TUN_V4 = "10.215.173.1"
        private const val TUN_V6 = "fd66:f0c5:7e70::1"
        private const val DNS_V4 = "10.215.173.53"
        private const val DNS_V6 = "fd66:f0c5:7e70::53"
        private const val POLL_TIMEOUT_MS = 60_000
        private const val EXPIRY_CHECK_INTERVAL_MS = 15_000L

        @Volatile var instance: FocusVpnService? = null
            private set
        @Volatile var running: Boolean = false
            private set
        @Volatile var enforcedNow: List<String> = emptyList()
            private set
        /** Diagnostic counter only; packet contents are never kept. */
        @Volatile var dropped: Long = 0
            private set

        /** Starts or reconfigures enforcement for the stored session. */
        fun apply(context: Context): Boolean {
            instance?.let { svc ->
                Handler(Looper.getMainLooper()).post { svc.applyStoredSession() }
                return true
            }
            return try {
                context.startService(Intent(context, FocusVpnService::class.java).setAction(ACTION_APPLY))
                true
            } catch (e: Exception) {
                // Background-start restrictions: surfaced to the user as an error state.
                Log.w(TAG, "could not start VPN service", e)
                false
            }
        }

        fun stop() {
            instance?.let { svc -> Handler(Looper.getMainLooper()).post { svc.shutdown() } }
        }
    }
}
