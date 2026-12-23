package com.example.focus_flow

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.AlarmClock
import android.telecom.TelecomManager
import android.view.inputmethod.InputMethodManager

/**
 * Which apps a whole-phone lock may block: those with a launcher icon, except the
 * ones needed to call, wake up, type and get around. Anything without an icon is
 * a system part (incoming calls, permission prompts) and must never be covered.
 */
class LockableApps(private val context: Context) {
    private val packages: PackageManager = context.packageManager
    private val known = mutableMapOf<String, Boolean>()

    private val essential: Set<String> = buildSet {
        add(context.packageName)
        addAll(listOf("com.android.phone", "com.samsung.android.incallui", "com.android.emergency"))
        context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage?.let(::add)
        // Only system apps: others could register for these actions as a way out.
        addAll(systemAppsFor(Intent(Intent.ACTION_DIAL, Uri.parse("tel:112"))))
        addAll(systemAppsFor(Intent(AlarmClock.ACTION_SHOW_ALARMS)))
        packages.resolveActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY)
            ?.let { add(it.activityInfo.packageName) }
        context.getSystemService(InputMethodManager::class.java)?.enabledInputMethodList?.forEach { add(it.packageName) }
    }

    operator fun contains(packageName: String): Boolean = known.getOrPut(packageName) {
        packageName !in essential && packages.getLaunchIntentForPackage(packageName) != null
    }

    private fun systemAppsFor(intent: Intent) = packages
        .queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
        .map { it.activityInfo }
        .filter { it.applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM != 0 }
        .map { it.packageName }
}
