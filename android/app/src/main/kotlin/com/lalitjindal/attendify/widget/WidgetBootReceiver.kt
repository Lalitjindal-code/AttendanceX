package com.lalitjindal.attendify.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Reschedules AlarmManager widget-update jobs after device reboot.
 *
 * AlarmManager alarms do not survive reboots, so this receiver
 * re-enqueues them via [WidgetScheduler.scheduleAll].
 */
class WidgetBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == "android.intent.action.QUICKBOOT_POWERON"
        ) {
            WidgetScheduler.scheduleAll(context)
        }
    }
}
