package com.example.focus_flow

import android.Manifest
import android.app.AppOpsManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    companion object {
        const val ACTION_FOCUS = "com.example.focus_flow.FOCUS"
        const val ACTION_WHOLE_PHONE = "com.example.focus_flow.WHOLE_PHONE"
    }

    private val CHANNEL = "focus_flow/native"

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    /** What a Quick Settings tile asked for, once: "focus", "wholePhone" or null. */
    private fun takeLaunchAction(): String? {
        // Reopening from the recent apps repeats the old intent.
        if ((intent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val action = when (intent?.action) {
            ACTION_FOCUS -> "focus"
            ACTION_WHOLE_PHONE -> "wholePhone"
            else -> return null
        }
        intent.action = Intent.ACTION_MAIN
        return action
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recreated by the system: the intent is the original one, already handled.
        if (savedInstanceState != null) intent?.action = Intent.ACTION_MAIN
        // Android 13+: the focus countdown notification needs runtime permission.
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler {
            call, result ->
            when (call.method) {
                "requestUsageStatsPermission" -> openSettings(result, Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                "requestOverlayPermission" -> openSettings(
                    result,
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                )
                "requestBatteryOptimizationPermission" -> openSettings(result, Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                "requestAccessibilityPermission" -> openSettings(result, Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                "openDateSettings" -> openSettings(result, Intent(Settings.ACTION_DATE_SETTINGS))
                "openAppInfo" -> openSettings(
                    result,
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                )
                "getPermissionStatus" -> result.success(permissionStatus())
                "syncRules" -> {
                    BlockStore(this).rulesJson = call.arguments as String
                    BlockerService.reload()
                    Reminders.checkHealth(this)
                    Reminders.update(this)
                    result.success(null)
                }
                "getUsage" -> {
                    val store = BlockStore(this)
                    val now = BlockClock(this).now(BlockRules.parse(store.rulesJson))
                    result.success(store.usageOn(now).mapValues { listOf(it.value.seconds, it.value.opens) })
                }
                "getClock" -> {
                    val clock = BlockClock(this)
                    val now = clock.now(BlockRules.parse(BlockStore(this).rulesJson))
                    result.success(mapOf("millis" to now.millis, "isTampered" to clock.isTampered(now)))
                }
                "takeLaunchAction" -> result.success(takeLaunchAction())
                "getInstalledApps" -> {
                    val pm = packageManager
                    val appList = pm.getInstalledApplications(0)
                        .filter { it.packageName != packageName && pm.getLaunchIntentForPackage(it.packageName) != null }
                        .map { mapOf("name" to pm.getApplicationLabel(it).toString(), "packageName" to it.packageName) }
                    result.success(appList)
                }
                "startService" -> {
                    val apps = call.argument<List<String>>("blockedApps") ?: emptyList()
                    val serviceIntent = Intent(this, FocusService::class.java).apply {
                        putStringArrayListExtra(FocusService.EXTRA_BLOCKED_APPS, ArrayList(apps))
                        putExtra(FocusService.EXTRA_REMAINING_SECONDS, call.argument<Int>("remainingSeconds") ?: 0)
                        putExtra(FocusService.EXTRA_RESTING, call.argument<Boolean>("resting") ?: false)
                    }
                    try {
                        // Updating an already-running foreground service is allowed from the
                        // background; starting a new one there may be refused (Android 12+).
                        if (FocusService.isRunning || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                            startService(serviceIntent)
                        } else {
                            startForegroundService(serviceIntent)
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        Log.w("FocusFlow", "Could not start focus service", e)
                        result.error("SERVICE_START_FAILED", e.message, null)
                    }
                }
                "stopService" -> {
                    if (FocusService.isRunning) {
                        startService(Intent(this, FocusService::class.java).setAction(FocusService.ACTION_STOP))
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun permissionStatus(): Map<String, Boolean> {
        val appOps = getSystemService(AppOpsManager::class.java)
        @Suppress("DEPRECATION")
        val usageMode = appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, applicationInfo.uid, packageName)
        return mapOf(
            "accessibility" to Reminders.isBlockerEnabled(this),
            "overlay" to Settings.canDrawOverlays(this),
            "usage" to (usageMode == AppOpsManager.MODE_ALLOWED),
            "battery" to getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName),
        )
    }

    /** Opens the first settings screen this device supports. */
    private fun openSettings(result: MethodChannel.Result, vararg intents: Intent) {
        for (intent in intents) {
            try {
                startActivity(intent)
                result.success(null)
                return
            } catch (e: Exception) {
                Log.w("FocusFlow", "Settings screen unavailable: ${intent.action}", e)
            }
        }
        result.error("SETTINGS_UNAVAILABLE", "No settings screen could be opened", null)
    }
}
