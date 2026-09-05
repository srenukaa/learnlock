package com.learnlock.learnlock

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context

class ForegroundDetector(context: Context) {
    private val usageStatsManager =
        context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager

    var currentForeground: String? = null
        private set

    // MIUI delays UsageEvents by 1-3s. Use large overlap so we never miss.
    private var lastQueryTime = System.currentTimeMillis() - 10000L

    fun poll(): String? {
        val now = System.currentTimeMillis()
        // Overlap 3s + keep 12s window. Cost is negligible (<100 events).
        val begin = maxOf(lastQueryTime - 3000L, now - 12000L)
        var success = false
        try {
            val events = usageStatsManager.queryEvents(begin, now)
            val event = UsageEvents.Event()
            var seenInWindow = 0
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                seenInWindow++
                android.util.Log.d(
                    "ForegroundDetector",
                    "evt type=${event.eventType} pkg=${event.packageName}",
                )
                if (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND ||
                    event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
                ) {
                    currentForeground = event.packageName
                }
            }
            if (seenInWindow == 0) {
                android.util.Log.d("ForegroundDetector", "no events in [$begin, $now]")
            }
            success = true
        } catch (e: Exception) {
            android.util.Log.w("ForegroundDetector", "queryEvents failed", e)
            return null
        } finally {
            if (success) lastQueryTime = now
        }
        return currentForeground
    }
}
