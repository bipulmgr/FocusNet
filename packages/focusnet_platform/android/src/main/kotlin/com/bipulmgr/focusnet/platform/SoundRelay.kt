package com.bipulmgr.focusnet.platform

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * While a session keeps the phone in Silent (see RingSilencer), FocusNet
 * sounds on behalf of everything that is NOT offline, so only the offline
 * apps go quiet:
 * - a ringing call from the phone app or an online app plays the phone's
 *   default ringtone (and vibrates if the phone was set to) until it is
 *   answered, declined or stops ringing;
 * - an alerting notification from an online app plays its channel's sound
 *   (normally the phone's default notification sound) once.
 *
 * Sounds play on the alarm stream (Silent doesn't mute it), scaled to the
 * ring / notification volume the phone had before the session.
 */
object SoundRelay {
    private const val TAG = "FocusSoundRelay"
    private const val CALL_CHECK_MS = 500L
    private const val MAX_RING_MS = 90_000L
    private const val NOTIF_GAP_MS = 1_500L

    private val handler = Handler(Looper.getMainLooper())
    private var ringtone: Ringtone? = null
    private var ringingKey: String? = null
    private var ringStartedAt = 0L
    private var lastNotifSoundAt = 0L
    private var appContext: Context? = null
    private val alerted = HashSet<String>()

    private val alarmAttrs: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    /** Called for every notification FocusNet leaves visible. */
    fun onAllowedNotification(service: NotificationListenerService, sbn: StatusBarNotification) {
        val ctx = service.applicationContext
        appContext = ctx
        val prevMode = RingSilencer.sessionPrevMode(ctx) ?: return
        if (sbn.packageName == ctx.packageName) return
        val n = sbn.notification
        if (n.category == Notification.CATEGORY_CALL) {
            if (isRingingCall(ctx, sbn)) startRinging(ctx, sbn.key, prevMode)
            return
        }
        if (sbn.isOngoing || (n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        // Updates of an "alert once" notification (progress, edits) stay quiet.
        val firstAlert = alerted.add(sbn.key)
        if ((n.flags and Notification.FLAG_ONLY_ALERT_ONCE) != 0 && !firstAlert) return
        if (alerted.size > 500) alerted.clear()
        val ranking = NotificationListenerService.Ranking()
        val ranked = runCatching { service.currentRanking.getRanking(sbn.key, ranking) }.getOrDefault(false)
        if (!ranked || ranking.importance < NotificationManager.IMPORTANCE_DEFAULT) return
        val channel = ranking.channel
        playNotification(ctx, channel?.sound, channel?.shouldVibrate() == true, prevMode)
    }

    fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (sbn.key == ringingKey) appContext?.let { stopRinging(it, "call notification removed") }
    }

    fun stopAll(context: Context) = stopRinging(context.applicationContext, "session ended")

    // ------------------------------------------------------------------ calls

    private fun isRingingCall(ctx: Context, sbn: StatusBarNotification): Boolean {
        val am = ctx.getSystemService(AudioManager::class.java) ?: return false
        if (am.mode == AudioManager.MODE_IN_CALL || am.mode == AudioManager.MODE_IN_COMMUNICATION) return false
        // An incoming call shows full-screen / heads-up; the ongoing "in call" one doesn't.
        return sbn.notification.fullScreenIntent != null || am.mode == AudioManager.MODE_RINGTONE
    }

    private fun startRinging(ctx: Context, key: String, prevMode: Int) {
        if (ringingKey == key) return
        stopRinging(ctx, "new call")
        ringingKey = key
        ringStartedAt = SystemClock.elapsedRealtime()
        if (prevMode == AudioManager.RINGER_MODE_NORMAL) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(ctx, RingtoneManager.TYPE_RINGTONE)
                ?: Settings.System.DEFAULT_RINGTONE_URI
            ringtone = play(ctx, uri, RingSilencer.sessionRingLevel(ctx), loop = true)
        }
        if (prevMode == AudioManager.RINGER_MODE_VIBRATE || vibrateWhenRinging(ctx)) {
            vibrate(ctx, longArrayOf(0, 1000, 1000), repeat = 0)
        }
        Log.i(TAG, "ringing for an allowed call")
        handler.removeCallbacks(callCheck)
        handler.postDelayed(callCheck, CALL_CHECK_MS)
    }

    private val callCheck = object : Runnable {
        override fun run() {
            val ctx = appContext ?: return
            if (ringingKey == null) return
            val am = ctx.getSystemService(AudioManager::class.java)
            val answered = am != null && (am.mode == AudioManager.MODE_IN_CALL || am.mode == AudioManager.MODE_IN_COMMUNICATION)
            when {
                answered -> stopRinging(ctx, "answered")
                SystemClock.elapsedRealtime() - ringStartedAt > MAX_RING_MS -> stopRinging(ctx, "timeout")
                else -> handler.postDelayed(this, CALL_CHECK_MS)
            }
        }
    }

    private fun stopRinging(ctx: Context, reason: String) {
        handler.removeCallbacks(callCheck)
        val wasRinging = ringingKey != null
        ringingKey = null
        runCatching { ringtone?.stop() }
        ringtone = null
        if (wasRinging) {
            runCatching { vibrator(ctx)?.cancel() }
            Log.i(TAG, "stopped ringing ($reason)")
        }
    }

    private fun vibrateWhenRinging(ctx: Context): Boolean =
        runCatching { Settings.System.getInt(ctx.contentResolver, "vibrate_when_ringing", 0) == 1 }.getOrDefault(false)

    // ---------------------------------------------------------- notifications

    private fun playNotification(ctx: Context, channelSound: Uri?, channelVibrates: Boolean, prevMode: Int) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastNotifSoundAt < NOTIF_GAP_MS) return // a burst of notifications sounds once
        if (ringingKey != null) return
        lastNotifSoundAt = now
        if (prevMode == AudioManager.RINGER_MODE_NORMAL && channelSound != null) {
            play(ctx, channelSound, RingSilencer.sessionNotificationLevel(ctx), loop = false)
        }
        if (channelVibrates || prevMode == AudioManager.RINGER_MODE_VIBRATE) {
            vibrate(ctx, longArrayOf(0, 250, 150, 250), repeat = -1)
        }
    }

    // ---------------------------------------------------------------- helpers

    private fun play(ctx: Context, uri: Uri, level: Float, loop: Boolean): Ringtone? = runCatching {
        val r = RingtoneManager.getRingtone(ctx, uri) ?: return null
        r.audioAttributes = alarmAttrs
        if (Build.VERSION.SDK_INT >= 28) {
            r.isLooping = loop
            // The alarm stream has its own volume; scale to the volume the
            // ringer / notifications had before the session.
            val am = ctx.getSystemService(AudioManager::class.java)
            val alarm = am?.let { it.getStreamVolume(AudioManager.STREAM_ALARM).toFloat() / it.getStreamMaxVolume(AudioManager.STREAM_ALARM).coerceAtLeast(1) } ?: 1f
            r.volume = if (alarm <= 0f) 0f else (level / alarm).coerceIn(0f, 1f)
        }
        r.play()
        r
    }.onFailure { Log.w(TAG, "play failed", it) }.getOrNull()

    private fun vibrator(ctx: Context): Vibrator? = ctx.getSystemService(Vibrator::class.java)

    private fun vibrate(ctx: Context, pattern: LongArray, repeat: Int) {
        val v = vibrator(ctx) ?: return
        if (!v.hasVibrator()) return
        runCatching {
            @Suppress("DEPRECATION")
            v.vibrate(VibrationEffect.createWaveform(pattern, repeat), alarmAttrs)
        }.onFailure { Log.w(TAG, "vibrate failed", it) }
    }
}
