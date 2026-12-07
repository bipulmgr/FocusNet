package com.bipulmgr.focusnet.platform

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log

/**
 * Silences an offline app's incoming-call ringtone.
 *
 * Messenger, Instagram and other VoIP apps get the call invite through
 * Google's push service and play the ringtone themselves, so hiding the
 * call notification does not stop the sound. While such an app is ringing,
 * FocusNet mutes the ring stream and unmutes it as soon as the ringtone
 * stops, after [MAX_MUTE_MS] at the latest, when a real phone call rings,
 * or when the session ends. The "muted by FocusNet" flag is persisted so a
 * killed process can never leave the ringer muted for good.
 */
object RingSilencer {
    private const val TAG = "FocusRingSilencer"
    private const val PREFS = "focusnet_ring"
    private const val KEY_MUTED_AT = "muted_at_wall"
    private const val KEY_PREV_MODE = "prev_ringer_mode"
    private const val CHECK_MS = 1_000L
    private const val GRACE_MS = 2_500L
    private const val MAX_MUTE_MS = 90_000L

    private val handler = Handler(Looper.getMainLooper())
    @Volatile private var mutedAt = 0L // elapsedRealtime, 0 = not muted by us
    private var appContext: Context? = null

    private val check = object : Runnable {
        override fun run() {
            val ctx = appContext ?: return
            if (mutedAt == 0L) return
            val elapsed = SystemClock.elapsedRealtime() - mutedAt
            val ringing = ringtonePlaying(ctx)
            when {
                elapsed > MAX_MUTE_MS -> restore(ctx, "timeout")
                elapsed > GRACE_MS && !ringing -> restore(ctx, "ring stopped")
                else -> handler.postDelayed(this, CHECK_MS)
            }
        }
    }

    private var watching: AudioManager.AudioPlaybackCallback? = null

    /**
     * During a session, watch for any ringtone starting. Some apps ring
     * before (or without) posting a call notification, so the notification
     * alone can't be the trigger. A ringtone with no allowed call showing
     * (the phone app's or an online app's call notification) belongs to an
     * offline app and is muted.
     */
    fun startWatching(context: Context) {
        val ctx = context.applicationContext
        appContext = ctx
        if (watching != null) return
        val am = ctx.getSystemService(AudioManager::class.java) ?: return
        val cb = object : AudioManager.AudioPlaybackCallback() {
            override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>) {
                if (mutedAt != 0L) return
                if (configs.none { it.audioAttributes.usage == AudioAttributes.USAGE_NOTIFICATION_RINGTONE }) return
                val s = SessionStore.get(ctx).load() ?: return
                if (!s.notificationManagement || s.isPaused || !FocusVpnService.running) return
                // Unknown (listener not bound): leave it, a real call may be ringing.
                if (FocusNotificationFilter.allowedCallShowing(ctx) != false) return
                silence(ctx)
            }
        }
        runCatching { am.registerAudioPlaybackCallback(cb, handler) }.onSuccess { watching = cb }
    }

    fun stopWatching(context: Context) {
        val cb = watching ?: return
        watching = null
        runCatching { context.applicationContext.getSystemService(AudioManager::class.java)?.unregisterAudioPlaybackCallback(cb) }
    }

    /** An offline app posted an incoming-call notification. */
    fun silence(context: Context) {
        val ctx = context.applicationContext
        appContext = ctx
        val am = ctx.getSystemService(AudioManager::class.java) ?: return
        if (mutedAt != 0L) {
            mutedAt = SystemClock.elapsedRealtime() // another ring: extend
            return
        }
        if (am.mode == AudioManager.MODE_IN_CALL) return // never touch audio during a real call
        val before = am.ringerMode
        if (before == AudioManager.RINGER_MODE_SILENT) return
        // Silent (not just a muted ring stream) also stops the app's own
        // ring vibration: Android drops ringtone vibrations in silent mode,
        // while a muted ring stream only switches the phone to vibrate.
        val nm = ctx.getSystemService(android.app.NotificationManager::class.java)
        val usedSilentMode = nm?.isNotificationPolicyAccessGranted == true &&
            runCatching { am.ringerMode = AudioManager.RINGER_MODE_SILENT }.isSuccess &&
            am.ringerMode == AudioManager.RINGER_MODE_SILENT
        if (!usedSilentMode) {
            if (before != AudioManager.RINGER_MODE_NORMAL || am.isStreamMute(AudioManager.STREAM_RING)) return
            val ok = runCatching {
                am.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_MUTE, 0)
            }.onFailure { Log.w(TAG, "mute failed", it) }.isSuccess
            if (!ok) return
        }
        prefs(ctx).edit().putInt(KEY_PREV_MODE, if (usedSilentMode) before else -1).apply()
        mutedAt = SystemClock.elapsedRealtime()
        prefs(ctx).edit().putLong(KEY_MUTED_AT, System.currentTimeMillis()).commit()
        Log.i(TAG, "muted ringer for an offline app's call")
        handler.removeCallbacks(check)
        handler.postDelayed(check, CHECK_MS)
    }

    /** Unmutes if FocusNet muted the ringer (also after a process restart). */
    fun restore(context: Context, reason: String) {
        val ctx = context.applicationContext
        val p = prefs(ctx)
        if (mutedAt == 0L && p.getLong(KEY_MUTED_AT, 0L) == 0L) return
        handler.removeCallbacks(check)
        mutedAt = 0L
        val prevMode = p.getInt(KEY_PREV_MODE, -1)
        p.edit().remove(KEY_MUTED_AT).remove(KEY_PREV_MODE).commit()
        val am = ctx.getSystemService(AudioManager::class.java) ?: return
        if (prevMode >= 0) {
            // Only undo our own change: leave it if the user picked a mode meanwhile.
            if (am.ringerMode == AudioManager.RINGER_MODE_SILENT) {
                runCatching { am.ringerMode = prevMode }.onFailure { Log.w(TAG, "ringer restore failed", it) }
            }
        } else {
            runCatching { am.adjustStreamVolume(AudioManager.STREAM_RING, AudioManager.ADJUST_UNMUTE, 0) }
                .onFailure { Log.w(TAG, "unmute failed", it) }
        }
        Log.i(TAG, "ringer restored ($reason)")
    }

    private fun ringtonePlaying(ctx: Context): Boolean {
        val am = ctx.getSystemService(AudioManager::class.java) ?: return false
        return runCatching {
            am.activePlaybackConfigurations.any {
                it.audioAttributes.usage == AudioAttributes.USAGE_NOTIFICATION_RINGTONE
            }
        }.getOrDefault(false)
    }

    private fun prefs(ctx: Context) =
        ctx.createDeviceProtectedStorageContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
