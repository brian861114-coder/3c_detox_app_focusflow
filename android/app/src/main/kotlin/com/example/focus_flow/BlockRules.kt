package com.example.focus_flow

import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

/** Why something is blocked: until when (null = no end time) and by which list or schedule. */
data class Block(val until: Long?, val source: String, val allowanceUsedUp: Boolean = false)

/** How much of its daily limits an always-on list has used. [isOpen]: it is being used right now. */
data class Usage(val seconds: Int = 0, val opens: Int = 0, val isOpen: Boolean = false)

/** The next start of a schedule. */
data class Start(val millis: Long, val name: String)

/**
 * What to block and when, as sent by lib/services/block_rules.dart; keep the two
 * in step. Plain Kotlin without Android calls, so it can be unit tested.
 */
class BlockRules private constructor(json: JSONObject) {
    private class Targets(json: JSONObject) {
        private val apps = json.getJSONArray("apps").strings().toSet()
        private val sites = json.getJSONArray("sites").strings()

        /** Set when the whole phone is locked: every other lockable app is blocked too. */
        private val allowed = json.optJSONArray("allowed")?.strings()?.toSet()

        fun match(packageName: String, url: String?, isLockable: (String) -> Boolean = { false }) =
            packageName in apps ||
                (url != null && sites.any { siteMatches(it, url) }) ||
                (allowed != null && packageName !in allowed && isLockable(packageName))
    }

    private class Session(json: JSONObject) {
        val scheduleId: String? = if (json.isNull("scheduleId")) null else json.getString("scheduleId")
        val locked = json.getBoolean("locked")
        val name = json.optString("name")
        val targets = Targets(json)
        private val periods = json.getJSONArray("periods").let { all ->
            List(all.length()) { all.getJSONArray(it).let { p -> p.getLong(0) to p.getLong(1) } }
        }
        private val end = periods.maxOfOrNull { it.second } ?: 0L

        /** End of the focus period containing [now], or null during rests. */
        fun activeUntil(now: Long) = periods.firstOrNull { now >= it.first && now < it.second }?.second
        fun isOver(now: Long) = now >= end
    }

    private class Schedule(json: JSONObject) {
        val id: String = json.getString("id")
        val name = json.optString("name")
        val locked = json.getBoolean("locked")
        val targets = Targets(json)
        private val weekdays = json.getJSONArray("weekdays").let { all -> List(all.length()) { all.getInt(it) } }
        private val startMinute = json.getInt("startMinute")
        private val durationMinutes = json.getInt("durationMinutes")
        private val skipUntil = json.getLong("skipUntil")

        /** End of the window containing [now], or null outside any window. */
        fun activeUntil(now: Long, zone: TimeZone): Long? {
            if (now < skipUntil) return null
            // Today's occurrence, then yesterday's in case it crosses midnight.
            for (daysAgo in 0..1) {
                val start = startOn(now, -daysAgo, zone) ?: continue
                val end = start + durationMinutes * 60_000L
                if (now in start until end) return end
            }
            return null
        }

        fun nextStart(now: Long, zone: TimeZone): Long? =
            (0..7).firstNotNullOfOrNull { days -> startOn(now, days, zone)?.takeIf { it > now && it >= skipUntil } }

        /** The start on the day [days] from [now], or null when that weekday is not chosen. */
        private fun startOn(now: Long, days: Int, zone: TimeZone): Long? {
            val start = Calendar.getInstance(zone).apply {
                timeInMillis = now
                add(Calendar.DAY_OF_MONTH, days)
                set(Calendar.HOUR_OF_DAY, startMinute / 60)
                set(Calendar.MINUTE, startMinute % 60)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            // Calendar counts from Sunday = 1; rules from Monday = 1.
            val weekday = (start.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            return start.timeInMillis.takeIf { weekday in weekdays }
        }
    }

    private class Always(json: JSONObject) {
        val id: String = json.getString("id")
        val name = json.optString("name")
        val locked = json.getBoolean("locked")
        val targets = Targets(json)

        /** 0 = no limit of that kind; a list without any limit is never usable. */
        private val dailySeconds = json.getInt("dailyMinutes") * 60
        private val dailyOpens = json.optInt("dailyOpens")
        val hasLimits = dailySeconds > 0 || dailyOpens > 0

        fun isUsable(usage: Usage) = hasLimits &&
            (dailySeconds == 0 || usage.seconds < dailySeconds) &&
            (dailyOpens == 0 || usage.isOpen || usage.opens < dailyOpens)
    }

    private val session = json.optJSONObject("session")?.let(::Session)
    private val schedules = json.getJSONArray("schedules").objects().map(::Schedule)
    private val always = json.getJSONArray("always").objects().map(::Always)
    private val strings: JSONObject = json.optJSONObject("strings") ?: JSONObject()

    val guard = json.getBoolean("guard")

    /** A wait that a changed clock could cut short, such as for a new password. */
    val isWaiting = json.optBoolean("waiting")

    val isEmpty = session == null && schedules.isEmpty() && always.isEmpty()

    fun hasString(key: String) = strings.has(key)
    fun string(key: String): String = strings.optString(key, key)

    /** Schedules in their window. A running session stands in for its own schedule, so its rests count. */
    private fun activeSchedules(now: Long, zone: TimeZone) = schedules.mapNotNull { schedule ->
        val replaced = session != null && session.scheduleId == schedule.id && !session.isOver(now)
        if (replaced) null else schedule.activeUntil(now, zone)?.let { schedule to it }
    }

    /**
     * Whether [packageName], showing [url] if it is a browser, is blocked at [now].
     * [usage] tells how much an always-on list was used today, [isLockable]
     * whether a whole-phone lock applies to an app; see LockableApps.
     */
    fun findBlock(
        packageName: String,
        url: String?,
        now: Long,
        isLockable: (String) -> Boolean = { false },
        zone: TimeZone = TimeZone.getDefault(),
        usage: (String) -> Usage,
    ): Block? {
        val unusable = always.filter { it.targets.match(packageName, url) && !it.isUsable(usage(it.id)) }
        if (unusable.isNotEmpty()) {
            val strictest = unusable.firstOrNull { !it.hasLimits } ?: unusable.first()
            return Block(null, strictest.name, allowanceUsedUp = strictest.hasLimits)
        }
        val blocks = mutableListOf<Block>()
        session?.activeUntil(now)?.let {
            if (session.targets.match(packageName, url, isLockable)) blocks += Block(it, session.name)
        }
        for ((schedule, end) in activeSchedules(now, zone)) {
            if (schedule.targets.match(packageName, url, isLockable)) blocks += Block(end, schedule.name)
        }
        return blocks.maxByOrNull { it.until ?: 0 }
    }

    /** Always-on lists whose daily limits this counts towards. */
    fun meteredLists(packageName: String, url: String?): List<String> =
        always.filter { it.hasLimits && it.targets.match(packageName, url) }.map { it.id }

    fun upcomingStarts(now: Long, zone: TimeZone = TimeZone.getDefault()): List<Start> =
        schedules.mapNotNull { schedule -> schedule.nextStart(now, zone)?.let { Start(it, schedule.name) } }

    /** Whether anything in force right now needs an unlock challenge to end. */
    fun isLocked(now: Long, zone: TimeZone = TimeZone.getDefault()): Boolean =
        // Between focus periods only a scheduled session stays locked; see FocusSession.activeLock.
        (session != null && session.locked && !session.isOver(now) &&
            (session.scheduleId != null || session.activeUntil(now) != null)) ||
            activeSchedules(now, zone).any { it.first.locked } ||
            always.any { it.locked }

    companion object {
        fun parse(json: String?): BlockRules? = json?.let { BlockRules(JSONObject(it)) }

        /**
         * [rule] with a dot is an address covering its subdomains, optionally
         * narrowed by a path; without one it is a keyword found anywhere in [url].
         */
        fun siteMatches(rule: String, url: String): Boolean {
            val address = url.lowercase().substringAfter("://")
            if ('.' !in rule) return rule in address
            val host = address.substringBefore('/').substringBefore('?').substringBefore('#').substringBefore(':')
            val ruleHost = rule.substringBefore('/')
            if (host != ruleHost && !host.endsWith(".$ruleHost")) return false
            if ('/' !in rule) return true
            val path = address.substringAfter('/', "").substringBefore('?').substringBefore('#')
            val rulePath = rule.substringAfter('/')
            return path == rulePath || path.startsWith("$rulePath/")
        }

        private val ADDRESS = Regex("""(?:https?://)?[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)+(?::\d+)?(?:[/?#]\S*)?""")

        /** The web address in an address bar's text, or null for hints and searches. */
        fun addressIn(text: String?): String? =
            text?.replace("\u200E", "")?.trim()?.let { ADDRESS.matchAt(it, 0)?.value }
    }
}

private fun JSONArray.strings() = List(length()) { getString(it) }
private fun JSONArray.objects() = List(length()) { getJSONObject(it) }
