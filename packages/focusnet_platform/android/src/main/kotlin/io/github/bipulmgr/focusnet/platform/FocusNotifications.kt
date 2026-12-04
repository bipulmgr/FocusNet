package io.github.bipulmgr.focusnet.platform

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import java.text.DateFormat
import java.util.Date

/** Ongoing session notification, plus paused / ended / error notices. */
object FocusNotifications {

    const val ID_SESSION = 7001
    const val ID_PAUSED = 7002
    const val ID_ENDED = 7003
    const val ID_ERROR = 7004

    private const val CH_SESSION = "focus_session"
    private const val CH_EVENTS = "focus_events"
    private val ACCENT = Color.parseColor("#6366F1")

    fun ensureChannels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(
            NotificationChannel(CH_SESSION, "Active focus session", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shows while FocusNet is keeping apps offline, with a button to end the session."
                setShowBadge(false)
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_EVENTS, "Session updates", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Tells you when a session ends or could not start."
            },
        )
    }

    private fun action(context: Context, action: String, req: Int): PendingIntent = PendingIntent.getBroadcast(
        context, req,
        Intent(context, FocusAlarmReceiver::class.java).setAction(action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun base(context: Context, channel: String): Notification.Builder {
        ensureChannels(context)
        return Notification.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_focusnet_status)
            .setColor(ACCENT)
            .setContentIntent(FocusEngine.launchIntent(context))
    }

    fun sessionNotification(context: Context, s: ActiveSession): Notification {
        val count = s.enforcedPackages.size
        val apps = if (count == 1) "1 app is offline" else "$count apps are offline"
        val text = s.endsAt?.let { "$apps until ${DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(it))}" }
            ?: "$apps until you end the session"
        val b = base(context, CH_SESSION)
            .setContentTitle(s.name)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_STATUS)
            .addAction(Notification.Action.Builder(null, "End session", action(context, FocusAlarmReceiver.ACTION_END, 1)).build())
            .addAction(Notification.Action.Builder(null, "Pause", action(context, FocusAlarmReceiver.ACTION_PAUSE, 2)).build())
        s.endsAt?.let {
            b.setWhen(it).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true)
        }
        return b.build()
    }

    fun showPaused(context: Context, s: ActiveSession) {
        post(
            context, ID_PAUSED,
            base(context, CH_SESSION)
                .setContentTitle("${s.name} is paused")
                .setContentText("All apps are online. Resume to take them offline again.")
                .setOngoing(true)
                .addAction(Notification.Action.Builder(null, "Resume", action(context, FocusAlarmReceiver.ACTION_RESUME, 3)).build())
                .addAction(Notification.Action.Builder(null, "End session", action(context, FocusAlarmReceiver.ACTION_END, 4)).build())
                .build(),
        )
    }

    fun showEnded(context: Context, name: String, expired: Boolean, reason: String? = null) {
        cancel(context, ID_SESSION)
        post(
            context, ID_ENDED,
            base(context, CH_EVENTS)
                .setContentTitle(if (expired) "$name finished" else "$name ended")
                .setContentText(reason ?: "All apps are back online.")
                .setAutoCancel(true)
                .build(),
        )
    }

    fun showError(context: Context, message: String) {
        post(
            context, ID_ERROR,
            base(context, CH_EVENTS)
                .setContentTitle("FocusNet could not restrict apps")
                .setContentText(message)
                .setStyle(Notification.BigTextStyle().bigText(message))
                .setAutoCancel(true)
                .build(),
        )
    }

    fun post(context: Context, id: Int, n: Notification) {
        runCatching { context.getSystemService(NotificationManager::class.java)?.notify(id, n) }
    }

    fun cancel(context: Context, id: Int) {
        context.getSystemService(NotificationManager::class.java)?.cancel(id)
    }
}
