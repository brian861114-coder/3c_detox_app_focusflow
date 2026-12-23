package com.example.focus_flow

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.TileService

/** Quick Settings tiles. The app itself starts the session, so its settings and checks apply. */
abstract class LaunchTile(private val action: String) : TileService() {
    override fun onClick() {
        super.onClick()
        if (isLocked) unlockAndRun(::launch) else launch()
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun launch() {
        val intent = Intent(this, MainActivity::class.java)
            .setAction(action)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(
                PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
            )
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}

class FocusTile : LaunchTile(MainActivity.ACTION_FOCUS)

class WholePhoneTile : LaunchTile(MainActivity.ACTION_WHOLE_PHONE)
