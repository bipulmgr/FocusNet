package io.github.bipulmgr.focusnet.platform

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
 * restricting. It never touches ongoing / foreground-service notifications,
 * alarms, protected apps (dialer, emergency alerts, system) or FocusNet's own.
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
        if (shouldDismiss(sbn)) runCatching { cancelNotification(sbn.key) }
    }

    fun sweepActive() {
        val list = runCatching { activeNotifications }.getOrNull() ?: return
        list.filter(::shouldDismiss).forEach { runCatching { cancelNotification(it.key) } }
    }

    private fun shouldDismiss(sbn: StatusBarNotification): Boolean {
        val session = SessionStore.get(this).load() ?: return false
        if (!session.notificationManagement || session.isPaused || !FocusVpnService.running) return false
        val pkg = sbn.packageName
        if (pkg == packageName) return false
        if (pkg !in session.enforcedPackages) return false
        if (AppCatalog.protectedPackages(this).containsKey(pkg)) return false
        val n = sbn.notification
        if (sbn.isOngoing || (n.flags and Notification.FLAG_FOREGROUND_SERVICE) != 0) return false
        if (n.category == Notification.CATEGORY_ALARM) return false
        return true
    }

    companion object {
        @Volatile private var connected: FocusNotificationFilter? = null

        fun isGranted(context: Context): Boolean {
            val nm = context.getSystemService(android.app.NotificationManager::class.java) ?: return false
            return nm.isNotificationListenerAccessGranted(ComponentName(context, FocusNotificationFilter::class.java))
        }

        /** Clears already-visible notifications from restricted apps when a session starts. */
        fun sweep(@Suppress("UNUSED_PARAMETER") context: Context) {
            connected?.sweepActive()
        }
    }
}
