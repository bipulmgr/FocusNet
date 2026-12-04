package io.github.bipulmgr.focusnet.platform

import java.time.LocalDateTime
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class EnforcementPlannerTest {
    private val own = "io.github.bipulmgr.focusnet"
    private val protected = setOf("com.android.settings", "com.google.android.dialer")

    @Test
    fun blocklistKeepsOnlySelectedApps() {
        val plan = EnforcementPlanner.plan("blocklist", listOf("com.whatsapp", "com.instagram.android"), emptyList(), protected, own)
        assertEquals(listOf("com.instagram.android", "com.whatsapp"), plan)
    }

    @Test
    fun neverRestrictsProtectedOrSelf() {
        val plan = EnforcementPlanner.plan("blocklist", listOf("com.android.settings", own, "com.whatsapp"), emptyList(), protected, own)
        assertEquals(listOf("com.whatsapp"), plan)
    }

    @Test
    fun emptySelectionProducesEmptyPlan() {
        // The caller must not establish a VPN for an empty plan (it would capture every app).
        assertTrue(EnforcementPlanner.plan("blocklist", emptyList(), emptyList(), protected, own).isEmpty())
        assertTrue(EnforcementPlanner.plan("blocklist", listOf(own), emptyList(), protected, own).isEmpty())
    }

    @Test
    fun allowlistBlocksEverythingElseEligible() {
        val installed = listOf("com.whatsapp", "com.android.chrome", "com.google.android.gm", "com.android.settings")
        val plan = EnforcementPlanner.plan("allowlist", listOf("com.android.chrome", "com.google.android.gm"), installed, protected, own)
        assertEquals(listOf("com.whatsapp"), plan)
    }
}

class ScheduleMathTest {
    private val zone = ZoneId.of("America/New_York")
    private fun ms(y: Int, mo: Int, d: Int, h: Int, mi: Int) = LocalDateTime.of(y, mo, d, h, mi).atZone(zone).toInstant().toEpochMilli()

    @Test
    fun weekdayWindowFindsNextMonday() {
        // Saturday 2026-12-05 10:00 → next Monday 2026-12-07 09:00–17:00
        val w = ScheduleWindow(setOf(1, 2, 3, 4, 5), 9 * 60, 17 * 60)
        val next = ScheduleMath.nextOccurrence(w, ms(2026, 12, 5, 10, 0), zone)
        assertNotNull(next)
        assertEquals(ms(2026, 12, 7, 9, 0), next.startMs)
        assertEquals(ms(2026, 12, 7, 17, 0), next.endMs)
    }

    @Test
    fun overnightWindowEndsNextDay() {
        val w = ScheduleWindow((1..7).toSet(), 22 * 60, 7 * 60)
        val next = ScheduleMath.nextOccurrence(w, ms(2026, 12, 4, 12, 0), zone)!!
        assertEquals(ms(2026, 12, 4, 22, 0), next.startMs)
        assertEquals(ms(2026, 12, 5, 7, 0), next.endMs)
        val active = ScheduleMath.activeOccurrence(w, ms(2026, 12, 5, 2, 0), zone)
        assertNotNull(active)
        assertEquals(ms(2026, 12, 4, 22, 0), active.startMs)
    }

    @Test
    fun dstSpringForwardWindowIsOneHourShorter() {
        // 2027-03-14: clocks jump 02:00 → 03:00 in New York.
        val w = ScheduleWindow(setOf(6), 22 * 60, 7 * 60) // Saturday night
        val occ = ScheduleMath.occurrenceOn(w, java.time.LocalDate.of(2027, 3, 13), zone)
        assertEquals(8L * 60 * 60 * 1000, occ.endMs - occ.startMs)
    }

    @Test
    fun noDaysMeansNoOccurrence() {
        assertNull(ScheduleMath.nextOccurrence(ScheduleWindow(emptySet(), 0, 60), 0, zone))
    }
}

class ActiveSessionTest {
    @Test
    fun focusedTimeExcludesPauses() {
        val s = ActiveSession(
            sessionId = "a", name = "Meeting", profileId = null, scheduleId = null, mode = "blocklist",
            selectedPackages = listOf("x"), enforcedPackages = listOf("x"),
            startedAt = 0, endsAt = 60_000, pausedAt = null, pausedTotalMs = 10_000, plannedMs = 50_000,
            notificationManagement = false,
        )
        assertEquals(50_000, s.focusedMs(60_000))
        assertTrue(s.isExpired(60_000))
        val paused = s.copy(pausedAt = 30_000)
        assertEquals(20_000, paused.focusedMs(40_000))
        assertTrue(!paused.isExpired(70_000))
    }
}
