package io.github.bipulmgr.focusnet.platform

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

/**
 * The persisted focus session. This is the single source of truth for the
 * native engine: the VPN service, alarms, boot receiver and notification
 * listener all read it, so a session survives the Flutter UI being closed,
 * the process being killed and the device restarting.
 */
data class ActiveSession(
    val sessionId: String,
    val name: String,
    val profileId: String?,
    val scheduleId: String?,
    val mode: String, // "blocklist" | "allowlist"
    val selectedPackages: List<String>,
    val enforcedPackages: List<String>,
    val startedAt: Long,
    val endsAt: Long?, // null = until turned off
    val pausedAt: Long?,
    val pausedTotalMs: Long,
    val plannedMs: Long?,
    val notificationManagement: Boolean,
    val errorCode: String? = null,
    val errorMessage: String? = null,
) {
    val isPaused: Boolean get() = pausedAt != null

    fun isExpired(now: Long): Boolean = endsAt != null && pausedAt == null && now >= endsAt

    /** Time actually spent restricted, excluding pauses. */
    fun focusedMs(now: Long): Long {
        val end = minOf(now, endsAt ?: now)
        val pausedNow = pausedAt?.let { (end - it).coerceAtLeast(0) } ?: 0
        return (end - startedAt - pausedTotalMs - pausedNow).coerceAtLeast(0)
    }

    fun toJson(): JSONObject = JSONObject().apply {
        put("sessionId", sessionId)
        put("name", name)
        put("profileId", profileId ?: JSONObject.NULL)
        put("scheduleId", scheduleId ?: JSONObject.NULL)
        put("mode", mode)
        put("selectedPackages", JSONArray(selectedPackages))
        put("enforcedPackages", JSONArray(enforcedPackages))
        put("startedAt", startedAt)
        put("endsAt", endsAt ?: JSONObject.NULL)
        put("pausedAt", pausedAt ?: JSONObject.NULL)
        put("pausedTotalMs", pausedTotalMs)
        put("plannedMs", plannedMs ?: JSONObject.NULL)
        put("notificationManagement", notificationManagement)
        put("errorCode", errorCode ?: JSONObject.NULL)
        put("errorMessage", errorMessage ?: JSONObject.NULL)
    }

    companion object {
        fun fromJson(o: JSONObject) = ActiveSession(
            sessionId = o.getString("sessionId"),
            name = o.optString("name", "Focus"),
            profileId = o.optStringOrNull("profileId"),
            scheduleId = o.optStringOrNull("scheduleId"),
            mode = o.optString("mode", "blocklist"),
            selectedPackages = o.optJSONArray("selectedPackages").toStringList(),
            enforcedPackages = o.optJSONArray("enforcedPackages").toStringList(),
            startedAt = o.getLong("startedAt"),
            endsAt = o.optLongOrNull("endsAt"),
            pausedAt = o.optLongOrNull("pausedAt"),
            pausedTotalMs = o.optLong("pausedTotalMs", 0),
            plannedMs = o.optLongOrNull("plannedMs"),
            notificationManagement = o.optBoolean("notificationManagement", false),
            errorCode = o.optStringOrNull("errorCode"),
            errorMessage = o.optStringOrNull("errorMessage"),
        )
    }
}

internal fun JSONObject.optStringOrNull(key: String): String? =
    if (isNull(key) || !has(key)) null else optString(key)

internal fun JSONObject.optLongOrNull(key: String): Long? =
    if (isNull(key) || !has(key)) null else optLong(key)

internal fun JSONArray?.toStringList(): List<String> {
    if (this == null) return emptyList()
    return (0 until length()).mapNotNull { i -> optString(i).takeIf { it.isNotEmpty() } }
}

internal fun JSONArray?.toIntList(): List<Int> {
    if (this == null) return emptyList()
    return (0 until length()).map { optInt(it) }
}

/**
 * SharedPreferences-backed store. Uses device-protected storage so the boot
 * receiver can read the session before the user unlocks after a restart.
 */
class SessionStore private constructor(private val prefs: SharedPreferences) {

    fun load(): ActiveSession? = prefs.getString(KEY_SESSION, null)?.let {
        runCatching { ActiveSession.fromJson(JSONObject(it)) }.getOrNull()
    }

    fun save(session: ActiveSession) {
        prefs.edit().putString(KEY_SESSION, session.toJson().toString()).commit()
    }

    fun clear() {
        prefs.edit().remove(KEY_SESSION).commit()
    }

    var lastEndReason: String?
        get() = prefs.getString(KEY_LAST_END, null)
        set(value) { prefs.edit().putString(KEY_LAST_END, value).apply() }

    /** Finished sessions waiting for the Flutter side to import them. */
    fun appendHistory(entry: JSONObject) {
        val arr = runCatching { JSONArray(prefs.getString(KEY_HISTORY, "[]")) }.getOrDefault(JSONArray())
        arr.put(entry)
        // Bound the queue: the app drains on every launch, this only guards
        // against a UI that is never opened.
        val trimmed = if (arr.length() > MAX_PENDING_HISTORY) {
            JSONArray().also { out -> for (i in arr.length() - MAX_PENDING_HISTORY until arr.length()) out.put(arr.get(i)) }
        } else arr
        prefs.edit().putString(KEY_HISTORY, trimmed.toString()).commit()
    }

    fun drainHistory(): JSONArray {
        val arr = runCatching { JSONArray(prefs.getString(KEY_HISTORY, "[]")) }.getOrDefault(JSONArray())
        prefs.edit().remove(KEY_HISTORY).commit()
        return arr
    }

    var schedulesJson: String
        get() = prefs.getString(KEY_SCHEDULES, "[]") ?: "[]"
        set(value) { prefs.edit().putString(KEY_SCHEDULES, value).commit() }

    companion object {
        private const val PREFS = "focusnet_engine"
        private const val KEY_SESSION = "active_session"
        private const val KEY_LAST_END = "last_end_reason"
        private const val KEY_HISTORY = "pending_history"
        private const val KEY_SCHEDULES = "schedules"
        private const val MAX_PENDING_HISTORY = 500

        @Volatile private var instance: SessionStore? = null

        fun get(context: Context): SessionStore = instance ?: synchronized(this) {
            instance ?: run {
                val storageContext = context.applicationContext.createDeviceProtectedStorageContext()
                SessionStore(storageContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)).also { instance = it }
            }
        }
    }
}
