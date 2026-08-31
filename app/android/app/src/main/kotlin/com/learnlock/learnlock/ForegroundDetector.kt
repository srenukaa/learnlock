package com.learnlock.learnlock

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context

class ForegroundDetector(context: Context) {
    private val usageStatsManager =
        context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager

    var currentForeground: String? = null
        private set

    // Use a wide rolling window to never miss events that arrive slightly late.
    // Querying only [lastQueryTime, now] with lastQueryTime = now can drop an
    // event whose timestamp is just before now but not yet flushed.
    private var lastQueryTime = System.currentTimeMillis() - 3000L

    fun poll(): String? {
        val now = System.currentTimeMillis()
        // Always look back 10 s, but not before the initial backdate
        val begin = maxOf(lastQueryTime - 500L, now - 10000L)
        try {
            val events = usageStatsManager.queryEvents(begin, now)
            val event = UsageEvents.Event()
            var seenInWindow = 0
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                seenInWindow++
                android.util.Log.i(
                    "ForegroundDetector",
                    "evt type=${event.eventType} pkg=${event.packageName} cls=${event.className}",
                )
                if (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND ||
                    event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
                ) {
                    currentForeground = event.packageName
                }
            }
            if (seenInWindow == 0) {
                android.util.Log.i("ForegroundDetector", "no events in [$begin, $now]")
            }
        } catch (e: Exception) {
            android.util.Log.w("ForegroundDetector", "queryEvents failed", e)
            return currentForeground
        }
        lastQueryTime = now
        return currentForeground
    }
}
