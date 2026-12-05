package com.bipulmgr.focusnet.platform

import android.app.Notification
import android.content.ComponentName
import android.content.Context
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

    fun sweepActive() {
        val list = runCatching { activeNotifications }.getOrNull() ?: return
        list.forEach(::handle)
    }

    private fun handle(sbn: StatusBarNotification) {
        val session = SessionStore.get(this).load() ?: return
        when (decide(sbn, session)) {
            Action.KEEP -> Unit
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
        if ((n.flags and Notification.FLAG_FOREGROUND_SERVICE) != 0) return Action.KEEP
        if (sbn.isOngoing) return if (n.category == Notification.CATEGORY_CALL) Action.SNOOZE else Action.KEEP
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
         * Clears already-visible notifications from restricted apps when a
         * session starts. Some phones (MIUI/HyperOS, ColorOS…) unbind
         * notification listeners when the app's process is killed; if access
         * is granted but the listener isn't connected, ask Android to rebind
         * it (onListenerConnected then sweeps).
         */
        fun sweep(context: Context) {
            val c = connected
            if (c != null) {
                c.sweepActive()
            } else if (isGranted(context)) {
                runCatching { requestRebind(ComponentName(context, FocusNotificationFilter::class.java)) }
            }
        }
    }
}
