package com.bipulmgr.focusnet.platform

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.time.ZoneId

/**
 * Recurring focus schedules. Each enabled schedule keeps exactly one alarm
 * armed for its next start. When it fires, a session starts with its end
 * pinned to the schedule's end time, and the following start is armed.
 *
 * Rules:
 * - Overlap: if a session is already running when a schedule starts, the
 *   running session wins and this occurrence is skipped.
 * - Times are wall-clock in the device's current zone, recomputed after
 *   TIME_CHANGED / TIMEZONE_CHANGED and on boot (DST handled by java.time).
 * - Precision: exact only when the user allows exact alarms; otherwise
 *   Android may start the session a few minutes late.
 */
object ScheduleManager {

    private const val TAG = "ScheduleManager"

    fun setAll(context: Context, schedules: JSONArray) {
        val store = SessionStore.get(context)
        // Cancel alarms for schedules that disappeared.
        val oldIds = parse(store.schedulesJson).map { it.getString("id") }.toSet()
        val newIds = (0 until schedules.length()).map { schedules.getJSONObject(it).getString("id") }.toSet()
        (oldIds - newIds).forEach { cancelAlarm(context, it) }
        store.schedulesJson = schedules.toString()
        rearmAll(context)
    }

    fun cancel(context: Context, id: String) {
        val store = SessionStore.get(context)
        val remaining = JSONArray()
        parse(store.schedulesJson).filter { it.getString("id") != id }.forEach { remaining.put(it) }
        store.schedulesJson = remaining.toString()
        cancelAlarm(context, id)
    }

    fun rearmAll(context: Context, startInProgress: Boolean = false) {
        val now = System.currentTimeMillis()
        val zone = ZoneId.systemDefault()
        for (s in parse(SessionStore.get(context).schedulesJson)) {
            val id = s.getString("id")
            if (!s.optBoolean("enabled", true)) { cancelAlarm(context, id); continue }
            // The phone was off (or the clock/zone changed) when this window
            // began: start the occurrence that is in progress now instead of
            // waiting for the next one.
            if (startInProgress && SessionStore.get(context).load() == null && ScheduleMath.activeOccurrence(window(s), now, zone) != null) {
                onScheduleAlarm(context, id) // starts it, then re-arms everything
                return
            }
            val next = ScheduleMath.nextOccurrence(window(s), now, zone)
            if (next == null) cancelAlarm(context, id) else FocusEngine.setAlarm(context, next.startMs, alarmIntent(context, id))
        }
    }

    fun onScheduleAlarm(context: Context, id: String?) {
        if (id == null) return
        val s = parse(SessionStore.get(context).schedulesJson).firstOrNull { it.getString("id") == id } ?: return
        val now = System.currentTimeMillis()
        val zone = ZoneId.systemDefault()
        // Alarms can be late; accept any occurrence still in progress.
        val occ = ScheduleMath.activeOccurrence(window(s), now + 60_000, zone)
        if (occ != null && occ.endMs > now && SessionStore.get(context).load() == null && s.optBoolean("enabled", true)) {
            val req = JSONObject().apply {
                put("sessionId", "sch-$id-${occ.startMs}")
                put("name", s.optString("name", "Scheduled focus"))
                put("profileId", s.opt("profileId") ?: JSONObject.NULL)
                put("packages", s.optJSONArray("packages") ?: JSONArray())
                put("mode", s.optString("mode", "blocklist"))
                put("notificationManagement", s.optBoolean("notificationManagement", false))
            }
            try {
                FocusEngine.start(context, req, scheduleId = id, scheduledEnd = occ.endMs)
            } catch (e: EngineException) {
                Log.w(TAG, "scheduled start failed: ${e.code}")
                FocusNotifications.showError(context, e.message ?: "A scheduled session could not start.")
            }
        }
        rearmAll(context)
    }

    private fun window(s: JSONObject) = ScheduleWindow(
        weekdays = s.optJSONArray("weekdays").toIntList().toSet(),
        startMinute = s.optInt("startMinute"),
        endMinute = s.optInt("endMinute"),
    )

    private fun parse(json: String): List<JSONObject> = runCatching {
        val arr = JSONArray(json)
        (0 until arr.length()).map { arr.getJSONObject(it) }
    }.getOrDefault(emptyList())

    private fun alarmIntent(context: Context, id: String): PendingIntent = PendingIntent.getBroadcast(
        context, 5000 + (id.hashCode() and 0x0fff),
        Intent(context, FocusAlarmReceiver::class.java)
            .setAction(FocusAlarmReceiver.ACTION_SCHEDULE_START)
            .setData(android.net.Uri.parse("focusnet://schedule/$id"))
            .putExtra(FocusAlarmReceiver.EXTRA_SCHEDULE_ID, id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun cancelAlarm(context: Context, id: String) {
        context.getSystemService(AlarmManager::class.java)?.cancel(alarmIntent(context, id))
    }
}
