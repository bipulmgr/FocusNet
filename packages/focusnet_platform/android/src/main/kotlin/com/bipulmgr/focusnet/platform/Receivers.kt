package com.bipulmgr.focusnet.platform

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Handles session expiry alarms, schedule alarms and notification actions.
 * Alarms and notification actions grant a short background-start allowance,
 * which is what lets the VPN start or stop while the UI is closed.
 */
class FocusAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        try {
            when (intent.action) {
                ACTION_EXPIRE -> FocusEngine.checkExpiry(app)
                ACTION_END -> {
                    val name = SessionStore.get(app).load()?.name
                    FocusEngine.stop(app, "user")
                    FocusNotifications.cancel(app, FocusNotifications.ID_SESSION)
                    if (name != null) FocusNotifications.showEnded(app, name, expired = false)
                }
                ACTION_PAUSE -> FocusEngine.pause(app)
                ACTION_RESUME -> FocusEngine.resume(app)
                ACTION_SCHEDULE_START -> ScheduleManager.onScheduleAlarm(app, intent.getStringExtra(EXTRA_SCHEDULE_ID))
            }
        } catch (e: EngineException) {
            Log.w("FocusAlarmReceiver", "${intent.action}: ${e.code}")
            FocusNotifications.showError(app, e.message ?: e.code)
        }
    }

    companion object {
        const val ACTION_EXPIRE = "com.bipulmgr.focusnet.action.EXPIRE"
        const val ACTION_END = "com.bipulmgr.focusnet.action.END"
        const val ACTION_PAUSE = "com.bipulmgr.focusnet.action.PAUSE"
        const val ACTION_RESUME = "com.bipulmgr.focusnet.action.RESUME"
        const val ACTION_SCHEDULE_START = "com.bipulmgr.focusnet.action.SCHEDULE_START"
        const val EXTRA_SCHEDULE_ID = "scheduleId"
    }
}

/**
 * Restores state after a reboot, an app update, or a clock / time-zone
 * change: resumes an unexpired session (if VPN consent still holds), ends an
 * expired one, and re-arms schedule alarms against the new wall clock.
 */
class FocusBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED",
            -> {
                FocusEngine.reconcile(app)
                // Boot or clock change may land inside a window that began while the
                // phone was off or before the change: start it now.
                ScheduleManager.rearmAll(app, startInProgress = intent.action != Intent.ACTION_MY_PACKAGE_REPLACED)
            }
        }
    }
}
