package com.example.focus_flow

import android.content.Context
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** The blocker's own storage, readable while the Flutter app is not running. */
class BlockStore(context: Context) {
    private val prefs = context.getSharedPreferences("block_rules", Context.MODE_PRIVATE)
    private val usage = context.getSharedPreferences("allowance_usage", Context.MODE_PRIVATE)

    var rulesJson: String?
        get() = prefs.getString("rules", null)
        set(value) = prefs.edit().putString("rules", value).apply()

    /** Today's use per always-on list; [now] decides which day it is. */
    fun usageOn(now: Moment): Map<String, Usage> {
        if (usage.getString(DAY, null) != dayOf(now)) return emptyMap()
        val ids = usage.all.keys.filter { it != DAY }.map { it.removePrefix(OPENS) }.toSet()
        return ids.associateWith { Usage(usage.getInt(it, 0), usage.getInt(OPENS + it, 0)) }
    }

    fun addUsage(now: Moment, listId: String, seconds: Int = 0, opens: Int = 0) {
        val used = usageOn(now)
        val old = used[listId] ?: Usage()
        usage.edit().apply {
            if (used.isEmpty()) clear()
            putString(DAY, dayOf(now))
            putInt(listId, old.seconds + seconds)
            putInt(OPENS + listId, old.opens + opens)
        }.apply()
    }

    private fun dayOf(now: Moment) =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = now.zone }.format(Date(now.millis))

    private companion object {
        const val DAY = "_day"
        const val OPENS = "opens:"
    }
}
