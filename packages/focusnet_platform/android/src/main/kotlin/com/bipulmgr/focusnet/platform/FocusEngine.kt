package com.bipulmgr.focusnet.platform

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import org.json.JSONArray
import org.json.JSONObject

class EngineException(val code: String, message: String) : Exception(message)

/**
 * Coordinates focus sessions: persistence, the VPN firewall, expiry alarms,
 * notifications and status events. All entry points (Flutter calls, alarms,
 * boot, notification actions, VPN callbacks) go through here so behaviour is
 * identical whether or not the UI is running.
 */
object FocusEngine {

    private val main = Handler(Looper.getMainLooper())
    private val listeners = mutableSetOf<(Map<String, Any?>) -> Unit>()

    // ---------------------------------------------------------------- status

    fun addListener(l: (Map<String, Any?>) -> Unit) { synchronized(listeners) { listeners += l } }
    fun removeListener(l: (Map<String, Any?>) -> Unit) { synchronized(listeners) { listeners -= l } }

    fun emit(context: Context) {
        val status = status(context)
        val snapshot = synchronized(listeners) { listeners.toList() }
        main.post { snapshot.forEach { runCatching { it(status) } } }
    }

    fun status(context: Context): Map<String, Any?> {
        val store = SessionStore.get(context)
        val s = store.load()
        val state = when {
            s == null -> "idle"
            s.isPaused -> "paused"
            s.errorCode != null -> "error"
            FocusVpnService.running -> "active"
            else -> "starting"
        }
        return mapOf(
            "state" to state,
            "sessionId" to s?.sessionId,
            "sessionName" to s?.name,
            "profileId" to s?.profileId,
            "mode" to (s?.mode ?: "blocklist"),
            "selectedPackages" to (s?.selectedPackages ?: emptyList<String>()),
            "enforcedPackages" to if (state == "active") FocusVpnService.enforcedNow else emptyList(),
            "startedAt" to s?.startedAt,
            "endsAt" to s?.endsAt,
            "pausedAt" to s?.pausedAt,
            "pausedTotalMs" to (s?.pausedTotalMs ?: 0L),
            "notificationManagement" to (s?.notificationManagement ?: false),
            "errorCode" to s?.errorCode,
            "errorMessage" to s?.errorMessage,
            "lastEndReason" to store.lastEndReason,
        )
    }

    // ------------------------------------------------------------- commands

    fun start(context: Context, req: JSONObject, scheduleId: String? = null, scheduledEnd: Long? = null) {
        if (VpnService.prepare(context) != null) {
            throw EngineException("vpn_not_authorized", "Allow FocusNet's local VPN first. It is how FocusNet takes apps offline.")
        }
        val mode = req.optString("mode", "blocklist")
        val selected = req.optJSONArray("packages").toStringList()
        if (selected.isEmpty() && mode == "blocklist") {
            throw EngineException("empty_selection", "Pick at least one app to take offline.")
        }
        val enforced = computeEnforced(context, mode, selected)
        if (enforced.isEmpty()) {
            throw EngineException("empty_selection", "None of the selected apps can be restricted. Protected apps always stay online.")
        }

        val store = SessionStore.get(context)
        store.load()?.let { finish(context, it, "replaced") }

        val now = System.currentTimeMillis()
        val durationMs = if (req.isNull("durationMs")) null else req.optLong("durationMs").takeIf { it > 0 }
        val endsAt = scheduledEnd ?: durationMs?.let { now + it }
        val session = ActiveSession(
            sessionId = req.optString("sessionId").ifEmpty { "s$now" },
            name = req.optString("name", "Focus"),
            profileId = req.optStringOrNull("profileId"),
            scheduleId = scheduleId,
            mode = mode,
            selectedPackages = selected,
            enforcedPackages = enforced,
            startedAt = now,
            endsAt = endsAt,
            pausedAt = null,
            pausedTotalMs = 0,
            plannedMs = endsAt?.let { it - now },
            notificationManagement = req.optBoolean("notificationManagement", false),
        )
        store.save(session)
        store.lastEndReason = null
        armExpiry(context, session)
        if (!FocusVpnService.apply(context)) {
            onEnforcementFailed(context, "background_start_blocked", "Android blocked FocusNet from starting in the background. Open FocusNet to start this session.")
        }
        emit(context)
    }

    fun updatePackages(context: Context, packages: List<String>) {
        val store = SessionStore.get(context)
        val s = store.load() ?: throw EngineException("no_session", "There is no active focus session.")
        val enforced = computeEnforced(context, s.mode, packages)
        if (enforced.isEmpty()) {
            // Removing every app is the same as ending the session; never run an empty VPN.
            stop(context, "user")
            return
        }
        store.save(s.copy(selectedPackages = packages, enforcedPackages = enforced, errorCode = null, errorMessage = null))
        if (!s.isPaused) FocusVpnService.apply(context)
        emit(context)
    }

    fun pause(context: Context) {
        val store = SessionStore.get(context)
        val s = store.load() ?: throw EngineException("no_session", "There is no active focus session.")
        if (s.isPaused) return
        store.save(s.copy(pausedAt = System.currentTimeMillis()))
        cancelExpiry(context)
        FocusVpnService.stop()
        FocusNotifications.showPaused(context, store.load()!!)
        emit(context)
    }

    fun resume(context: Context) {
        val store = SessionStore.get(context)
        val s = store.load() ?: throw EngineException("no_session", "There is no active focus session.")
        if (VpnService.prepare(context) != null) {
            throw EngineException("vpn_not_authorized", "VPN access was turned off for FocusNet. Allow it again to resume.")
        }
        val pausedAt = s.pausedAt
        if (pausedAt == null) {
            // Not paused: "resume" retries enforcement after an error.
            store.save(s.copy(errorCode = null, errorMessage = null))
            FocusNotifications.cancel(context, FocusNotifications.ID_ERROR)
            if (!FocusVpnService.apply(context)) {
                onEnforcementFailed(context, "background_start_blocked", "Android blocked FocusNet from starting in the background. Open FocusNet to retry.")
            }
            emit(context)
            return
        }
        val pausedFor = (System.currentTimeMillis() - pausedAt).coerceAtLeast(0)
        val resumed = s.copy(
            pausedAt = null,
            pausedTotalMs = s.pausedTotalMs + pausedFor,
            endsAt = s.endsAt?.plus(pausedFor),
            errorCode = null,
            errorMessage = null,
        )
        store.save(resumed)
        FocusNotifications.cancel(context, FocusNotifications.ID_PAUSED)
        armExpiry(context, resumed)
        FocusVpnService.apply(context)
        emit(context)
    }

    fun extend(context: Context, byMs: Long) {
        val store = SessionStore.get(context)
        val s = store.load() ?: throw EngineException("no_session", "There is no active focus session.")
        val end = s.endsAt ?: return // indefinite sessions have nothing to extend
        val extended = s.copy(endsAt = end + byMs, plannedMs = (s.plannedMs ?: 0) + byMs)
        store.save(extended)
        if (!extended.isPaused) armExpiry(context, extended)
        FocusVpnService.instance?.refreshNotification()
        emit(context)
    }

    /** Ends the session and restores connectivity. Safe to call with no session. */
    fun stop(context: Context, reason: String) {
        val store = SessionStore.get(context)
        store.load()?.let { finish(context, it, reason) }
        FocusVpnService.stop()
        emit(context)
    }

    /** Emergency override: always succeeds in returning the device to normal. */
    fun restoreAll(context: Context) {
        stop(context, "restore_all")
        FocusNotifications.cancel(context, FocusNotifications.ID_PAUSED)
        FocusNotifications.cancel(context, FocusNotifications.ID_SESSION)
    }

    fun checkExpiry(context: Context) {
        val s = SessionStore.get(context).load() ?: return
        if (s.isExpired(System.currentTimeMillis())) {
            stop(context, if (s.scheduleId != null) "schedule_end" else "expired")
            FocusNotifications.showEnded(context, s.name, expired = true)
        }
    }

    /**
     * Brings native state back in line with the stored session after boot,
     * app update, a process restart or the UI opening.
     */
    fun reconcile(context: Context) {
        val s = SessionStore.get(context).load()
        if (s == null) {
            FocusVpnService.stop()
            return
        }
        if (s.isExpired(System.currentTimeMillis())) {
            checkExpiry(context)
            return
        }
        if (s.isPaused) return
        if (VpnService.prepare(context) != null) {
            stop(context, "vpn_revoked")
            FocusNotifications.showEnded(context, s.name, expired = false, reason = "VPN access for FocusNet was turned off, so all apps are back online.")
            return
        }
        armExpiry(context, s)
        if (!FocusVpnService.running) FocusVpnService.apply(context)
    }

    // ------------------------------------------------------ service callbacks

    fun onEnforcementActive(context: Context, enforced: List<String>) {
        val store = SessionStore.get(context)
        store.load()?.let { if (it.errorCode != null) store.save(it.copy(errorCode = null, errorMessage = null)) }
        FocusNotificationFilter.sweep(context)
        emit(context)
    }

    fun onEnforcementFailed(context: Context, code: String, message: String) {
        val store = SessionStore.get(context)
        val s = store.load()
        if (s == null) { emit(context); return }
        if (code == "empty_selection") {
            stop(context, "error")
            store.lastEndReason = "empty_selection"
        } else {
            store.save(s.copy(errorCode = code, errorMessage = message))
            FocusNotifications.showError(context, message)
        }
        emit(context)
    }

    fun onVpnRevoked(context: Context) {
        val s = SessionStore.get(context).load() ?: return
        // Connectivity is already restored (the tunnel is gone). End the
        // session instead of fighting the user or the other VPN.
        stop(context, "vpn_revoked")
        FocusNotifications.showEnded(
            context, s.name, expired = false,
            reason = "Another VPN started or FocusNet's VPN was turned off, so all apps are back online.",
        )
    }

    // -------------------------------------------------------------- helpers

    fun otherVpnActive(context: Context): Boolean {
        if (FocusVpnService.running) return false
        val cm = context.getSystemService(ConnectivityManager::class.java) ?: return false
        val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
        return caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
    }

    private fun computeEnforced(context: Context, mode: String, selected: List<String>): List<String> {
        val protected = AppCatalog.protectedPackages(context).keys
        val eligible = if (mode == "allowlist") {
            AppCatalog.launchableApps(context, includeSystem = true).filter { !it.isProtected }.map { it.packageName }
        } else emptyList()
        val installedSelected = if (mode == "allowlist") selected else selected.filter { AppCatalog.isInstalled(context, it) }
        return EnforcementPlanner.plan(mode, installedSelected, eligible, protected, context.packageName)
    }

    private fun finish(context: Context, s: ActiveSession, reason: String) {
        RingSilencer.restore(context, "session ended")
        RingSilencer.sessionStopped(context)
        val store = SessionStore.get(context)
        val now = System.currentTimeMillis()
        val endedAt = if (reason == "expired" || reason == "schedule_end") minOf(now, s.endsAt ?: now) else now
        store.appendHistory(JSONObject().apply {
            put("sessionId", s.sessionId)
            put("name", s.name)
            put("profileId", s.profileId ?: JSONObject.NULL)
            put("startedAt", s.startedAt)
            put("endedAt", endedAt)
            put("focusedMs", s.focusedMs(endedAt))
            put("plannedMs", s.plannedMs ?: JSONObject.NULL)
            put("packages", JSONArray(s.enforcedPackages))
            put("endReason", reason)
        })
        store.clear()
        store.lastEndReason = reason
        cancelExpiry(context)
        FocusNotifications.cancel(context, FocusNotifications.ID_PAUSED)
    }

    // --------------------------------------------------------------- alarms

    private fun expiryIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, REQ_EXPIRY,
        Intent(context, FocusAlarmReceiver::class.java).setAction(FocusAlarmReceiver.ACTION_EXPIRE),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun armExpiry(context: Context, s: ActiveSession) {
        val end = s.endsAt ?: run { cancelExpiry(context); return }
        setAlarm(context, end, expiryIntent(context))
    }

    private fun cancelExpiry(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(expiryIntent(context))
    }

    /**
     * Exact when the user allowed exact alarms; otherwise an inexact
     * allow-while-idle alarm (Android may deliver it several minutes late in
     * Doze). The VPN service also re-checks expiry on screen-on and while
     * draining packets, so restricted apps never stay blocked noticeably
     * longer than planned once the phone is in use.
     */
    fun setAlarm(context: Context, atMs: Long, pi: PendingIntent) {
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        if (canScheduleExact(context)) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi)
        }
    }

    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < 31) return true
        return context.getSystemService(AlarmManager::class.java)?.canScheduleExactAlarms() == true
    }

    fun launchIntent(context: Context): PendingIntent? {
        val intent = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return null
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        return PendingIntent.getActivity(context, REQ_LAUNCH, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private const val REQ_EXPIRY = 4100
    private const val REQ_LAUNCH = 4101
}
