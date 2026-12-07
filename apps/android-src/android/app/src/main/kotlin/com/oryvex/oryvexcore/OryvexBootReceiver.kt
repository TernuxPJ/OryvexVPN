package com.oryvex.oryvexcore

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Re-schedules OryvexVPN background update & notice checks after phone reboot. */
class OryvexBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED ||
            intent?.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            OryvexUpdateNoticeJobService.schedule(context)
        }
    }
}
