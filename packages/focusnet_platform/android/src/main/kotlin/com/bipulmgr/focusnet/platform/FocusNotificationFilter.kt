package com.bipulmgr.focusnet.platform

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Optional notification management. Runs only if the user grants
 * Notification access in system settings AND turns it on for a session.
 *
 * Privacy: this reads only the posting package name, flags and category to
 * decide whether to dismiss. Titles, text and extras are never read, stored
 * or transmitted.
 *
 * Safety: it only touches notifications from apps FocusNet is currently
 * restricting. It never touches foreground-service notifications, alarms,
 * other ongoing notifications (except ringing calls, which it snoozes),
 * protected apps (dialer, emergency alerts, system) or FocusNet's own.
 */
class FocusNotificationFilter : NotificationListenerService() {

    private var sweeping = false

    override fun onListenerConnected() {
        super.onListenerConnected()
        connected = this
        sweepActive()
    }

    override fun onListenerDisconnected() {
        if (connected === this) connected = null
        super.onListenerDisconnected()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        handle(sbn)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        SoundRelay.onNotificationRemoved(sbn)
    }

    fun sweepActive() {
        val list = runCatching { activeNotifications }.getOrNull() ?: return
        sweeping = true
        try { list.forEach(::handle) } finally { sweeping = false }
    }

    private fun handle(sbn: StatusBarNotification) {
        val session = SessionStore.get(this).load()
        if (session == null) {
            RingSilencer.restore(this, "no session")
            return
        }
        val isCall = sbn.notification.category == Notification.CATEGORY_CALL
        val action = decide(sbn, session)
        if (isCall) {
            if (action == Action.KEEP) {
                // A real phone call (or an online app's call) must ring.
                if (sbn.packageName != packageName) RingSilencer.restore(this, "allowed call")
            } else {
                // Offline VoIP apps play the ringtone themselves; hiding the
                // notification alone leaves it ringing.
                RingSilencer.silence(this)
            }
        }
        when (action) {
            Action.KEEP -> if (!sweeping) SoundRelay.onAllowedNotification(this, sbn)
            Action.CANCEL -> runCatching { cancelNotification(sbn.key) }
            // Ringing calls (Messenger, Instagram, Telegram…) are posted as
            // ongoing notifications, which listeners can't cancel. Snoozing
            // hides them; the call can't connect anyway while the app is offline.
            Action.SNOOZE -> runCatching {
                val left = session.endsAt?.let { it - System.currentTimeMillis() } ?: CALL_SNOOZE_MS
                snoozeNotification(sbn.key, left.coerceIn(60_000L, CALL_SNOOZE_MS))
            }
        }
    }

    private fun decide(sbn: StatusBarNotification, session: ActiveSession): Action {
        if (!session.notificationManagement || session.isPaused || !FocusVpnService.running) return Action.KEEP
        val pkg = sbn.packageName
        if (pkg == packageName) return Action.KEEP
        if (pkg !in session.enforcedPackages) return Action.KEEP
        if (AppCatalog.protectedPackages(this).containsKey(pkg)) return Action.KEEP
        val n = sbn.notification
        if (n.category == Notification.CATEGORY_ALARM) return Action.KEEP
        // Incoming calls: many apps (Messenger, Telegram, Signal…) ring from a
        // foreground service, so check the call category before the FGS rule
        // below or the ringing call is never hidden.
        if (n.category == Notification.CATEGORY_CALL) {
            return if (sbn.isOngoing || (n.flags and Notification.FLAG_FOREGROUND_SERVICE) != 0) Action.SNOOZE else Action.CANCEL
        }
        if ((n.flags and Notification.FLAG_FOREGROUND_SERVICE) != 0) return Action.KEEP
        if (sbn.isOngoing) return Action.KEEP
        return Action.CANCEL
    }

    private enum class Action { KEEP, CANCEL, SNOOZE }

    companion object {
        @Volatile private var connected: FocusNotificationFilter? = null
        private const val CALL_SNOOZE_MS = 60 * 60 * 1000L

        fun isGranted(context: Context): Boolean {
            val nm = context.getSystemService(android.app.NotificationManager::class.java) ?: return false
            return nm.isNotificationListenerAccessGranted(ComponentName(context, FocusNotificationFilter::class.java))
        }

        /**
         * True when a call that must ring is showing: a ringing notification
         * of category CALL from an app that is not offline (the phone app,
         * an online VoIP app). Null when the listener is not bound.
         */
        fun allowedCallShowing(context: Context): Boolean? {
            val c = connected ?: return null
            val session = SessionStore.get(context).load()
            val offline = session?.enforcedPackages?.toSet() ?: emptySet()
            val list = runCatching { c.activeNotifications }.getOrNull() ?: return null
            return list.any {
                it.notification.category == Notification.CATEGORY_CALL &&
                    it.packageName != context.packageName && it.packageName !in offline
            }
        }

        /** True while Android has this listener bound and delivering notifications. */
        val isConnected: Boolean get() = connected != null

        /**
         * Clears already-visible notifications from restricted apps when a
         * session starts, and makes sure the listener is actually bound.
         */
        fun sweep(context: Context) {
            val c = connected
            if (c != null) c.sweepActive() else ensureBound(context)
        }

        private val mainHandler = Handler(Looper.getMainLooper())
        @Volatile private var lastToggleAt = 0L

        /**
         * Notification access can be granted while the listener is not bound:
         * MIUI/HyperOS (and some ColorOS/OneUI builds) unbind listeners when
         * they kill the app's process and never bind them again, so nothing
         * is hidden although the switch in Settings is on. Ask Android to
         * rebind; if it ignores that (MIUI does), disable and re-enable the
         * listener component, which makes the notification service bind it
         * again. onListenerConnected then sweeps.
         */
        fun ensureBound(context: Context) {
            if (connected != null || !isGranted(context)) return
            val app = context.applicationContext
            val component = ComponentName(app, FocusNotificationFilter::class.java)
            runCatching { requestRebind(component) }
            mainHandler.postDelayed({
                if (connected != null || !isGranted(app)) return@postDelayed
                val now = SystemClock.elapsedRealtime()
                if (lastToggleAt != 0L && now - lastToggleAt < MIN_TOGGLE_INTERVAL_MS) return@postDelayed
                lastToggleAt = now
                Log.i(TAG, "listener not bound after rebind request; toggling component")
                runCatching {
                    val pm = app.packageManager
                    pm.setComponentEnabledSetting(component, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                    pm.setComponentEnabledSetting(component, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
                }.onFailure { Log.w(TAG, "component toggle failed", it) }
                runCatching { requestRebind(component) }
            }, REBIND_GRACE_MS)
        }

        private const val TAG = "FocusNotifFilter"
        private const val REBIND_GRACE_MS = 2_000L
        private const val MIN_TOGGLE_INTERVAL_MS = 60_000L
    }
}
