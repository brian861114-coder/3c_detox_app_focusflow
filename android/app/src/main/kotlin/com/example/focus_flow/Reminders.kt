package com.example.focus_flow

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * Notifications that must arrive without the app running: ten minutes and one
 * minute before a schedule starts, and when blocking has been switched off.
 */
object Reminders {
    val MINUTES_BEFORE = listOf(10, 1)
    private const val CHANNEL_ID = "reminders"
    private const val START_ID = 2
    private const val HEALTH_ID = 3
    private const val ACTION_START = "com.example.focus_flow.REMIND_START"
    private const val ACTION_HEALTH = "com.example.focus_flow.CHECK_HEALTH"
    private const val EXTRA_START = "start"

    fun isBlockerEnabled(context: Context): Boolean {
        val services = Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES).orEmpty()
        val blocker = ComponentName(context, BlockerService::class.java)
        return services.split(':').any { ComponentName.unflattenFromString(it) == blocker }
    }

    /** Sets the alarm for the next reminder and keeps the health check going. */
    fun update(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val rules = readRules(context)
        val now = BlockClock(context).now(rules)

        val next = rules?.upcomingStarts(now.millis, now.zone).orEmpty()
            .flatMap { start -> MINUTES_BEFORE.map { start.millis - it * 60_000L to start.millis } }
            .filter { it.first > now.millis }
            .minByOrNull { it.first }
        if (next == null) {
            alarms.cancel(broadcast(context, ACTION_START))
        } else {
            val (at, start) = next
            val intent = broadcast(context, ACTION_START, start)
            val canBeExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()
            // By the hardware counter, since the phone's clock may be wrong.
            val due = SystemClock.elapsedRealtime() + (at - now.millis)
            if (canBeExact) alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, due, intent)
            else alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, due, intent)
        }

        val health = broadcast(context, ACTION_HEALTH)
        if (rules == null || rules.isEmpty) {
            alarms.cancel(health)
        } else {
            alarms.setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_HALF_HOUR, AlarmManager.INTERVAL_HALF_HOUR, health,
            )
        }
    }

    /** Warns when there are rules but the accessibility service that applies them is off. */
    fun checkHealth(context: Context) {
        val rules = readRules(context)
        if (rules == null || rules.isEmpty || isBlockerEnabled(context)) {
            context.getSystemService(NotificationManager::class.java)?.cancel(HEALTH_ID)
        } else if (rules.hasString("health_title")) {
            notify(context, HEALTH_ID, rules.string("health_title"), rules.string("health_text"))
        }
    }

    fun onAlarm(context: Context, intent: Intent) {
        if (intent.action == ACTION_START) remind(context, intent.getLongExtra(EXTRA_START, 0))
        checkHealth(context)
        // Also after a restart, an update or a clock change, which drop or misplace alarms.
        update(context)
    }

    private fun remind(context: Context, start: Long) {
        // Rules written before an update have no texts until the app is opened.
        val rules = readRules(context)?.takeIf { it.hasString("remind_title") } ?: return
        val now = BlockClock(context).now(rules)
        // The schedule may have been changed, or the alarm delivered too late.
        val names = rules.upcomingStarts(now.millis, now.zone).filter { it.millis == start }.map { it.name }
        if (names.isEmpty()) return
        val minutes = ((start - now.millis + 59_999) / 60_000).coerceAtLeast(1)
        notify(
            context, START_ID,
            rules.string("remind_title").replace("{count}", "$minutes"),
            names.distinct().joinToString("、"),
        )
    }

    private fun notify(context: Context, id: Int, title: String, text: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, context.getString(R.string.reminder_channel), NotificationManager.IMPORTANCE_HIGH),
            )
        }
        val openApp = PendingIntent.getActivity(
            context, id, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        manager.notify(
            id,
            NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_leaf)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(openApp)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .build(),
        )
    }

    private fun readRules(context: Context): BlockRules? = try {
        BlockRules.parse(BlockStore(context).rulesJson)
    } catch (e: org.json.JSONException) {
        Log.e("FocusFlow", "Unreadable block rules", e)
        null
    }

    private fun broadcast(context: Context, action: String, start: Long = 0) = PendingIntent.getBroadcast(
        context, 0,
        Intent(context, ReminderReceiver::class.java).setAction(action).putExtra(EXTRA_START, start),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders.onAlarm(context, intent)
}
