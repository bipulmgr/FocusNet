package io.github.bipulmgr.focusnet.platform

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * Pure decision logic, kept free of Android types so it is unit-tested on
 * the JVM (see `src/test`).
 */
object EnforcementPlanner {

    /**
     * Returns the packages whose traffic must be routed into the local VPN
     * and discarded.
     *
     * - blocklist: the selected apps, minus protected ones.
     * - allowlist: every eligible launchable app except the selected ones.
     *
     * The result never contains FocusNet itself or a protected app. An empty
     * result means "nothing to enforce"; the caller must NOT establish a VPN
     * in that case, because a VPN with no allowed apps captures every app.
     */
    fun plan(
        mode: String,
        selected: Collection<String>,
        eligibleInstalled: Collection<String>,
        protectedPackages: Set<String>,
        ownPackage: String,
    ): List<String> {
        val excluded = protectedPackages + ownPackage
        val chosen = when (mode) {
            "allowlist" -> eligibleInstalled.filter { it !in selected }
            else -> selected.toList()
        }
        return chosen.filter { it.isNotBlank() && it !in excluded }.distinct().sorted()
    }
}

/** A recurring focus window. Minutes are local wall-clock minutes after midnight. */
data class ScheduleWindow(
    val weekdays: Set<Int>, // ISO 1 = Monday … 7 = Sunday
    val startMinute: Int,
    val endMinute: Int,
)

data class Occurrence(val startMs: Long, val endMs: Long)

object ScheduleMath {

    /**
     * Next occurrence that starts strictly after [nowMs], evaluated in
     * [zone] so DST transitions and time-zone changes are handled by
     * java.time (a start inside a DST gap moves forward by the gap length).
     * Overnight windows (end <= start) end on the following day.
     */
    fun nextOccurrence(window: ScheduleWindow, nowMs: Long, zone: ZoneId): Occurrence? {
        if (window.weekdays.isEmpty()) return null
        val now = Instant.ofEpochMilli(nowMs).atZone(zone)
        for (offset in 0..7) {
            val date = now.toLocalDate().plusDays(offset.toLong())
            if (date.dayOfWeek.value !in window.weekdays) continue
            val occ = occurrenceOn(window, date, zone)
            if (occ.startMs > nowMs) return occ
        }
        return null
    }

    /** The occurrence currently in progress at [nowMs], if any. */
    fun activeOccurrence(window: ScheduleWindow, nowMs: Long, zone: ZoneId): Occurrence? {
        if (window.weekdays.isEmpty()) return null
        val today = Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate()
        for (offset in listOf(0L, -1L)) {
            val date = today.plusDays(offset)
            if (date.dayOfWeek.value !in window.weekdays) continue
            val occ = occurrenceOn(window, date, zone)
            if (nowMs >= occ.startMs && nowMs < occ.endMs) return occ
        }
        return null
    }

    fun occurrenceOn(window: ScheduleWindow, date: LocalDate, zone: ZoneId): Occurrence {
        val start = ZonedDateTime.of(date, minuteToTime(window.startMinute), zone)
        val endDate = if (window.endMinute <= window.startMinute) date.plusDays(1) else date
        val end = ZonedDateTime.of(endDate, minuteToTime(window.endMinute), zone)
        return Occurrence(start.toInstant().toEpochMilli(), end.toInstant().toEpochMilli())
    }

    private fun minuteToTime(m: Int): LocalTime {
        val clamped = m.coerceIn(0, 24 * 60 - 1)
        return LocalTime.of(clamped / 60, clamped % 60)
    }

    @Suppress("unused")
    fun isoDay(day: DayOfWeek): Int = day.value
}
