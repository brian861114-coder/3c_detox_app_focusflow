package com.example.focus_flow

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class BlockRulesTest {
    private val chrome = "com.android.chrome"
    private val minute = 60_000L
    private val q = '"'

    private fun rules(session: String = "null", schedules: String = "", always: String = "") = BlockRules.parse(
        """{"guard":true,"session":$session,"schedules":[$schedules],"always":[$always],"strings":{}}""",
    )!!

    private fun BlockRules.block(app: String, url: String?, now: Long, usage: Usage = Usage()) = findBlock(app, url, now) { usage }

    /** 2026-12-23 is a Wednesday (weekday 3). */
    private fun at(day: Int, hour: Int, min: Int = 0) =
        Calendar.getInstance().apply { clear(); set(2026, Calendar.DECEMBER, day, hour, min) }.timeInMillis

    private fun schedule(id: String = "s", weekdays: String = "[3]", start: Int = 23 * 60, length: Int = 120, skipUntil: Long = 0) =
        """{"id":"$id","name":"night","locked":true,"weekdays":$weekdays,"startMinute":$start,"durationMinutes":$length,
           "skipUntil":$skipUntil,"apps":["app"],"sites":["x.com"]}"""

    private fun always(minutes: Int, locked: Boolean = false, opens: Int = 0) =
        """{"id":"a","name":"forums","locked":$locked,"dailyMinutes":$minutes,"dailyOpens":$opens,"apps":["app"],"sites":["ptt.cc","hentai"]}"""

    @Test
    fun `addresses cover subdomains but not lookalikes`() {
        assertTrue(BlockRules.siteMatches("x.com", "https://x.com/home"))
        assertTrue(BlockRules.siteMatches("x.com", "mobile.X.com"))
        assertFalse(BlockRules.siteMatches("x.com", "netflix.com"))
        assertFalse(BlockRules.siteMatches("x.com", "google.com/search?q=x.com"))
        assertFalse(BlockRules.siteMatches("x.com", "x.com.tw"))
        assertTrue(BlockRules.siteMatches("gamer.com.tw", "forum.gamer.com.tw/B.php?bsn=1"))
    }

    @Test
    fun `a path narrows an address and keywords match anywhere`() {
        assertTrue(BlockRules.siteMatches("youtube.com/shorts", "m.youtube.com/shorts/abc"))
        assertFalse(BlockRules.siteMatches("youtube.com/shorts", "youtube.com/watch?v=1"))
        assertFalse(BlockRules.siteMatches("youtube.com/shorts", "youtube.com/shortstory"))
        assertTrue(BlockRules.siteMatches("hentai", "e-hentai.org/g/1"))
    }

    @Test
    fun `address bar hints and searches are not addresses`() {
        assertNull(BlockRules.addressIn("Search or type web address"))
        assertNull(BlockRules.addressIn("搜尋或輸入網址"))
        assertNull(BlockRules.addressIn(null))
        assertEquals("x.com/home", BlockRules.addressIn("\u200Ex.com/home"))
        assertEquals("x.com", BlockRules.addressIn("x.com. Search or enter address"))
    }

    @Test
    fun `a session blocks during focus periods only`() {
        val r = rules(
            session = """{"scheduleId":null,"locked":true,"apps":["app"],"sites":["x.com"],
                "periods":[[0,${25 * minute}],[${30 * minute},${40 * minute}]]}""",
        )
        assertEquals(25 * minute, r.block("app", null, 10 * minute)?.until)
        assertNotNull(r.block(chrome, "x.com", 10 * minute))
        assertNull(r.block(chrome, "example.com", 10 * minute))
        assertNull(r.block("app", null, 27 * minute))
        assertTrue(r.isLocked(10 * minute))
        assertFalse(r.isLocked(27 * minute))
        assertNotNull(r.block("app", null, 31 * minute))
        assertNull(r.block("app", null, 41 * minute))
    }

    @Test
    fun `a schedule works without a session and crosses midnight`() {
        val r = rules(schedules = schedule())
        assertNull(r.block("app", null, at(23, 22, 59)))
        assertEquals(at(24, 1), r.block("app", null, at(23, 23))?.until)
        assertNotNull(r.block(chrome, "x.com", at(24, 0, 59)))
        assertNull(r.block("app", null, at(24, 1)))
        assertNull(r.block("app", null, at(24, 23, 30)))
    }

    @Test
    fun `an unlocked schedule stays off until its window ends`() {
        assertNull(rules(schedules = schedule(skipUntil = at(24, 1))).block("app", null, at(23, 23, 30)))
    }

    @Test
    fun `a session's rests apply to the schedule that started it but not to others`() {
        val now = at(23, 23, 30)
        val session = """{"scheduleId":"s","locked":true,"apps":["app"],"sites":[],
            "periods":[[0,${now - minute}],[${now + minute},${now + 2 * minute}]]}"""
        assertNull(rules(session, schedule()).block("app", null, now))
        assertTrue(rules(session).isLocked(now))
        assertNotNull(rules(session, schedule() + "," + schedule(id = "other")).block("app", null, now))
        // Once the session is over the schedule applies again.
        assertNotNull(rules(session, schedule()).block("app", null, now + 3 * minute))
    }

    @Test
    fun `a whole phone lock blocks every lockable app that is not allowed`() {
        val r = rules(
            session = """{"scheduleId":null,"locked":true,"apps":["listed"],"sites":["x.com"],
                "allowed":["line","listed",$q$chrome$q],"periods":[[0,$minute]]}""",
        )
        val lockable = { app: String -> app != "dialer" }
        fun blocked(app: String, url: String? = null, now: Long = 0) = r.findBlock(app, url, now, lockable) { Usage() } != null
        assertTrue(blocked("game"))
        assertFalse(blocked("line"))
        assertFalse(blocked("dialer"))
        // The block list still counts for allowed apps.
        assertTrue(blocked("listed"))
        assertFalse(blocked(chrome, "example.com"))
        assertTrue(blocked(chrome, "x.com"))
        assertFalse(blocked("game", now = minute))
        assertFalse(rules(schedules = schedule()).findBlock("game", null, at(23, 23), lockable) { Usage() } != null)
    }

    @Test
    fun `always on blocks at once, or after its daily allowance`() {
        assertEquals(Block(null, "forums"), rules(always = always(0)).block("app", null, 0))
        val limited = rules(always = always(10))
        assertNull(limited.block(chrome, "www.ptt.cc/bbs", 0, Usage(seconds = 599)))
        assertEquals(listOf("a"), limited.meteredLists(chrome, "www.ptt.cc/bbs"))
        assertEquals(emptyList<String>(), limited.meteredLists(chrome, "example.com"))
        assertEquals(Block(null, "forums", allowanceUsedUp = true), limited.block("app", null, 0, Usage(seconds = 600)))
        assertFalse(limited.isLocked(0))
        assertTrue(rules(always = always(10, locked = true)).isLocked(0))
    }

    @Test
    fun `opens are limited, but never interrupt the current one`() {
        val r = rules(always = always(0, opens = 3))
        assertNull(r.block("app", null, 0, Usage(opens = 2)))
        assertNull(r.block("app", null, 0, Usage(seconds = 99_999, opens = 3, isOpen = true)))
        assertNotNull(r.block("app", null, 0, Usage(opens = 3)))
        // With both limits, whichever runs out first counts.
        val both = rules(always = always(10, opens = 3))
        assertNotNull(both.block("app", null, 0, Usage(seconds = 600, opens = 1, isOpen = true)))
        assertNotNull(both.block("app", null, 0, Usage(seconds = 1, opens = 3)))
    }

    @Test
    fun `a block names what caused it`() {
        assertEquals("night", rules(schedules = schedule()).block("app", null, at(23, 23))?.source)
    }

    @Test
    fun `upcoming starts skip the running window and unlocked ones`() {
        val r = rules(schedules = schedule(weekdays = "[3,4]"))
        assertEquals(listOf(Start(at(23, 23), "night")), r.upcomingStarts(at(23, 22, 50)))
        assertEquals(at(24, 23), r.upcomingStarts(at(23, 23)).single().millis)
        assertEquals(at(30, 23), r.upcomingStarts(at(24, 23)).single().millis)
        assertEquals(at(24, 23), rules(schedules = schedule(weekdays = "[3,4]", skipUntil = at(24, 1))).upcomingStarts(at(23, 22)).single().millis)
    }

    @Test
    fun `schedules follow the given time zone`() {
        val utc = java.util.TimeZone.getTimeZone("UTC")
        val now = Calendar.getInstance(utc).apply { clear(); set(2026, Calendar.DECEMBER, 23, 23, 30) }.timeInMillis
        val r = rules(schedules = schedule())
        assertTrue(r.isLocked(now, utc))
        assertFalse(r.isLocked(now, java.util.TimeZone.getTimeZone("GMT+3")))
    }

    @Test
    fun `rules written by older versions can still be read`() {
        val old = BlockRules.parse("""{"guard":false,"session":null,"schedules":[],"always":[
            {"id":"a","locked":true,"dailyMinutes":10,"apps":["app"],"sites":[]}]}""")!!
        assertFalse(old.isWaiting)
        assertFalse(old.hasString("remind_title"))
        assertNull(old.block("app", null, 0, Usage(seconds = 1)))
    }
}
