package com.example.focus_flow

import android.content.Context
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import java.util.TimeZone
import kotlin.math.abs

/** A point in time together with the zone schedules are read in. */
data class Moment(val millis: Long, val zone: TimeZone)

/**
 * The time blocking goes by. While something is locked, changing the phone's clock
 * or time zone by hand has no effect: time is carried on from the last trusted
 * reading with the hardware counter, and over a restart with the known error of
 * the phone's clock. Network-provided time is always accepted.
 */
class BlockClock(private val context: Context) {
    private companion object {
        const val DRIFT_MS = 2_000L
        const val TAMPERED_MS = 60_000L
        const val TOLERANCE_MS = 5 * 60_000L
    }

    private val prefs = context.getSharedPreferences("block_clock", Context.MODE_PRIVATE)

    /** The trusted time given [rules]; the system time when nothing depends on it. */
    fun now(rules: BlockRules?): Moment {
        val trusted = Moment(trustedMillis(), trustedZone())
        val isProtected = rules != null && (rules.isWaiting || rules.isLocked(trusted.millis, trusted.zone))
        val moment = if (isProtected) trusted else Moment(unprotectedMillis(), TimeZone.getDefault())
        record(moment)
        return moment
    }

    /** Whether the phone's clock or zone currently differs from [moment]. */
    fun isTampered(moment: Moment): Boolean =
        abs(System.currentTimeMillis() - moment.millis) > TAMPERED_MS ||
            TimeZone.getDefault().getOffset(moment.millis) != moment.zone.getOffset(moment.millis)

    /** A clock set by hand still loses against the network, or a schedule could be put off. */
    private fun unprotectedMillis(): Long {
        val system = System.currentTimeMillis()
        if (isOn(Settings.Global.AUTO_TIME)) return system
        return networkMillis()?.takeIf { abs(it - system) > TOLERANCE_MS } ?: system
    }

    private fun trustedMillis(): Long {
        val system = System.currentTimeMillis()
        val isAutomatic = isOn(Settings.Global.AUTO_TIME)
        // Without network time there is no telling whether automatic time was already corrected.
        if (isAutomatic && Build.VERSION.SDK_INT < 33) return system
        val expected = predictedMillis() ?: (system + prefs.getLong("error", 0))
        if (isAutomatic && abs(system - expected) <= TOLERANCE_MS) return system
        return networkMillis()?.takeIf { abs(it - expected) > TOLERANCE_MS } ?: expected
    }

    private fun trustedZone(): TimeZone {
        val stored = prefs.getString("zone", null) ?: return TimeZone.getDefault()
        // In flight mode an "automatic" zone may be one that was just picked by hand.
        val isDetected = isOn(Settings.Global.AUTO_TIME_ZONE) && !isOn(Settings.Global.AIRPLANE_MODE_ON)
        return if (isDetected) TimeZone.getDefault() else TimeZone.getTimeZone(stored)
    }

    /** Null after a restart, when the counter has started over. */
    private fun predictedMillis(): Long? {
        if (prefs.getInt("boot", -1) != bootCount()) return null
        return prefs.getLong("millis", 0) + SystemClock.elapsedRealtime() - prefs.getLong("elapsed", 0)
    }

    private fun record(moment: Moment) {
        val predicted = predictedMillis()
        val error = moment.millis - System.currentTimeMillis()
        val isCurrent = predicted != null && abs(predicted - moment.millis) < DRIFT_MS &&
            abs(error - prefs.getLong("error", 0)) < DRIFT_MS
        if (isCurrent && prefs.getString("zone", null) == moment.zone.id) return
        prefs.edit()
            .putLong("millis", moment.millis)
            .putLong("elapsed", SystemClock.elapsedRealtime())
            .putLong("error", error)
            .putInt("boot", bootCount())
            .putString("zone", moment.zone.id)
            .apply()
    }

    private fun networkMillis(): Long? {
        if (Build.VERSION.SDK_INT < 33) return null
        return try {
            SystemClock.currentNetworkTimeClock().millis()
        } catch (_: java.time.DateTimeException) {
            null
        }
    }

    private fun isOn(setting: String) = Settings.Global.getInt(context.contentResolver, setting, 0) == 1
    private fun bootCount() = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0)
}
