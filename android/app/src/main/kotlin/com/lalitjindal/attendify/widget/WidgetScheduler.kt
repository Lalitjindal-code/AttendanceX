package com.lalitjindal.attendify.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.util.Calendar

/**
 * Receiver that re-renders the Attendify widget when triggered by AlarmManager.
 */
class WidgetUpdateAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pendingResult = goAsync()
        CoroutineScope(Dispatchers.Main).launch {
            try {
                // Re-render the Glance widget with whatever is currently in SharedPreferences
                AttendifyWidget().updateAll(context)
                // Re-schedule for the next class boundary or midnight rollover
                WidgetScheduler.scheduleAll(context)
            } finally {
                pendingResult.finish()
            }
        }
    }
}

/**
 * Schedules exact alarms using AlarmManager to update the widget at every class
 * start/end boundary and at midnight for next-day rollover.
 */
object WidgetScheduler {

    private fun parseMinutes(timeStr: String): Int? {
        val parts = timeStr.split(":")
        if (parts.size < 2) return null
        val h = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        if (h !in 0..23 || m !in 0..59) return null
        return h * 60 + m
    }

    fun scheduleAll(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        // Read schedule from SharedPreferences
        val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        val raw = prefs.getString("attendify_widget_data", null)

        val cal = Calendar.getInstance()
        val todayDart = if (cal.get(Calendar.DAY_OF_WEEK) == Calendar.SUNDAY) 7 else cal.get(Calendar.DAY_OF_WEEK) - 1

        val transitionTimes = mutableListOf<Int>() // minutes since midnight
        try {
            val obj = JSONObject(raw ?: "{}")
            val arr = obj.getJSONArray("cards")
            for (i in 0 until arr.length()) {
                val cardObj = arr.getJSONObject(i)
                if (cardObj.getInt("dayOfWeek") == todayDart) {
                    parseMinutes(cardObj.optString("startTime", ""))?.let { transitionTimes.add(it) }
                    parseMinutes(cardObj.optString("endTime", ""))?.let { transitionTimes.add(it) }
                }
            }
        } catch (_: Exception) {}

        val nowMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val nextTransition = transitionTimes.filter { it >= nowMinutes }.minOrNull()

        val targetCal = Calendar.getInstance().apply {
            if (nextTransition != null) {
                set(Calendar.HOUR_OF_DAY, nextTransition / 60)
                set(Calendar.MINUTE, nextTransition % 60)
            } else {
                // Roll over cleanly at 00:01 tomorrow
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 1)
            }
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) {
                add(Calendar.MINUTE, 1)
            }
        }

        val intent = Intent(context, WidgetUpdateAlarmReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            1001,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetCal.timeInMillis, pendingIntent)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetCal.timeInMillis, pendingIntent)
                }
            } else {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetCal.timeInMillis, pendingIntent)
            }
        } catch (_: Exception) {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, targetCal.timeInMillis, pendingIntent)
        }
    }
}
