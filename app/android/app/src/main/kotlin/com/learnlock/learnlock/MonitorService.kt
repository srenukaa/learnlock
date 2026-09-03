package com.learnlock.learnlock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.WindowManager

class MonitorService : Service() {

    private lateinit var detector: ForegroundDetector
    private lateinit var handler: Handler
    private lateinit var handlerThread: android.os.HandlerThread
    private var lastLockLaunch = mutableMapOf<String, Long>()
    private var lastLoggedForeground: String? = null

    private val pollRunnable = object : Runnable {
        override fun run() {
            Log.d(TAG, "pollRunnable tick")
            checkForeground()
            handler.postDelayed(this, POLL_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        Log.i(TAG, "onCreate")
        detector = ForegroundDetector(this)
        handlerThread = android.os.HandlerThread("MonitorPoll")
        handlerThread.start()
        handler = Handler(handlerThread.looper)
        isRunning = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.i(TAG, "onStartCommand action=${intent?.action} startId=$startId")
        when (intent?.action) {
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
            else -> {
                // Android 15 STICKY restart comes directly to onStartCommand without
                // going through startWithOverlayBridge — ensure a visible overlay
                // exists before the FGS check.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
                    synchronized(bridgeLock) {
                        if (bridgeView == null && Settings.canDrawOverlays(this)) {
                            try {
                                val wm = getSystemService(WINDOW_SERVICE) as WindowManager
                                val v = android.view.View(this)
                                val p = WindowManager.LayoutParams(
                                    2, 2,
                                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                                        WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                                        WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                                    android.graphics.PixelFormat.TRANSLUCENT,
                                )
                                wm.addView(v, p)
                                bridgeView = v
                                Handler(Looper.getMainLooper()).postDelayed({ removeBridge() }, 4000L)
                            } catch (e: Exception) {
                                Log.w(TAG, "onStart overlay bridge failed", e)
                            }
                        }
                    }
                }
                try {
                    startInForeground()
                    Log.i(TAG, "startInForeground success, posting poll")
                    // Don't remove bridge immediately — let the 4s delayed removal handle it
                } catch (e: Exception) {
                    val isFgsDenied = e is android.app.ForegroundServiceStartNotAllowedException ||
                        e.cause is android.app.ForegroundServiceStartNotAllowedException ||
                        e is SecurityException ||
                        e.message?.contains("POST_NOTIFICATIONS") == true
                    if (isFgsDenied) {
                        Log.w(TAG, "FGS start denied from bg (Android 15 visible-overlay / POST_NOTIFICATIONS) — stopping", e)
                        stopSelf()
                        return START_NOT_STICKY
                    }
                    throw e
                }
                handler.removeCallbacks(pollRunnable)
                Log.i(TAG, "posting pollRunnable")
                handler.post(pollRunnable)
            }
        }
        return START_STICKY
    }

    private fun checkForeground() {
        val fgRaw = detector.poll()
        val locked = NativeBridge.lockedPackages(this)
        val unlocked = fgRaw?.let { NativeBridge.isUnlocked(this, it) } ?: false
        val unlockUntil = fgRaw?.let { NativeBridge.unlockUntil(this, it) } ?: 0L
        val nowElapsed = android.os.SystemClock.elapsedRealtime()
        val remaining = if (unlockUntil > 0 && unlocked) (unlockUntil - nowElapsed) / 1000 else 0L
        Log.d(TAG, "poll raw=$fgRaw locked=$locked isUnlocked=$unlocked remaining=${remaining}s visible=${LockActivity.visible}")
        val foreground = fgRaw ?: return
        if (foreground != lastLoggedForeground) {
            Log.i(TAG, "foreground changed -> $foreground")
            lastLoggedForeground = foreground
        }
        if (foreground !in locked) {
            Log.d(TAG, "not locked: $foreground")
            return
        }
        if (unlocked) {
            Log.d(TAG, "isUnlocked true for $foreground remaining=${remaining}s, skip")
            return
        } else if (unlockUntil != 0L) {
            Log.i(TAG, "expired for $foreground (was unlocked until $unlockUntil elapsed, now $nowElapsed) -> will lock")
        }
        if (LockActivity.visible) {
            Log.d(TAG, "LockActivity visible, skip")
            return
        }

        val now = System.currentTimeMillis()
        val last = lastLockLaunch[foreground] ?: 0L
        if (now - last < DUPLICATE_LAUNCH_GUARD_MS) {
            Log.d(TAG, "guard skip for $foreground (${now - last}ms ago)")
            return
        }
        // Prune stale guard entries >1h
        if (lastLockLaunch.size > 20) {
            val cutoff = now - 3600000L
            lastLockLaunch.entries.removeIf { it.value < cutoff }
        }
        lastLockLaunch[foreground] = now

        Log.i(TAG, "LOCK HIT: $foreground is locked & expired -> launching lock activity")
        val launched = launchLockActivity(foreground)
        if (!launched) {
            // BAL blocked — allow faster retry (1s) instead of full guard
            lastLockLaunch[foreground] = now - DUPLICATE_LAUNCH_GUARD_MS + 1000L
        }
    }

    /**
     * Launch LockActivity with Android 10+ BAL workaround.
     * Requires SYSTEM_ALERT_WINDOW — uses a temporary 2x2 overlay as
     * a visible window so the system allows background activity launch.
     * Falls back to direct startActivity if overlay not available.
     * Returns true if launch was attempted without BAL exception.
     */
    private fun launchLockActivity(foreground: String): Boolean {
        val intent = LockActivity.createIntent(this, foreground)
        var bridgeAddedHere = false
        // On Android Q+ BAL is enforced. Ensure a visible overlay exists.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && Settings.canDrawOverlays(this)) {
            synchronized(bridgeLock) {
                if (bridgeView == null) {
                    try {
                        val wm = getSystemService(WINDOW_SERVICE) as WindowManager
                        val v = android.view.View(this)
                        val p = WindowManager.LayoutParams(
                            2, 2,
                            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                            android.graphics.PixelFormat.TRANSLUCENT,
                        )
                        wm.addView(v, p)
                        bridgeView = v
                        bridgeAddedHere = true
                        Log.d(TAG, "BAL bridge overlay added for $foreground")
                    } catch (e: Exception) {
                        Log.w(TAG, "BAL bridge add failed", e)
                    }
                } else {
                    Log.d(TAG, "BAL bridge already exists for $foreground")
                }
            }
        }
        // Post to main looper — BAL checks are looser on main thread and
        // we need to avoid calling from HandlerThread.
        var launched = false
        var balBlocked = false
        var ex: Exception? = null
        // Try synchronous first from this thread (applicationContext can start)
        try {
            // If we have a bridge, give WM a frame to register it as visible (16ms)
            if (bridgeAddedHere) Thread.sleep(50)
            startActivity(intent)
            launched = true
            Log.i(TAG, "LockActivity startActivity succeeded for $foreground")
        } catch (e: Exception) {
            ex = e
            val msg = e.message ?: ""
            balBlocked = e is SecurityException || msg.contains("Background activity") || msg.contains("BAL") || msg.contains("not allowed to start service")
            if (balBlocked) {
                Log.w(TAG, "BAL blocked for $foreground (sync) — trying main-looper post", e)
                // Retry via main looper — sometimes allowed where bg thread is not
                try {
                    Handler(Looper.getMainLooper()).post {
                        try {
                            startActivity(intent)
                            Log.i(TAG, "LockActivity startActivity via main looper succeeded for $foreground")
                        } catch (e2: Exception) {
                            Log.w(TAG, "BAL blocked even via main looper for $foreground", e2)
                        }
                    }
                    // Consider it handled — poll will retry if still not visible
                    launched = false
                    balBlocked = true
                } catch (e2: Exception) {
                    Log.w(TAG, "Failed to post to main looper", e2)
                    launched = false
                    balBlocked = true
                }
            } else {
                Log.w(TAG, "Failed to launch lock activity for $foreground", e)
            }
        } finally {
            if (bridgeAddedHere) {
                Handler(Looper.getMainLooper()).postDelayed({ removeBridge() }, 3000L)
            }
        }
        if (balBlocked && ex != null) {
            Log.w(TAG, "BAL blocked for $foreground — will retry after 1s", ex)
            return false
        }
        return launched
    }

    private fun startInForeground() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Use LOW to avoid heads-up / sound on every poll / app open.
            // Existing installs with DEFAULT channel need migration — delete and recreate.
            val existing = manager.getNotificationChannel(CHANNEL_ID)
            if (existing != null && existing.importance != NotificationManager.IMPORTANCE_LOW) {
                try { manager.deleteNotificationChannel(CHANNEL_ID) } catch (_: Exception) {}
            }
            val ch = NotificationChannel(
                CHANNEL_ID,
                "App blocking",
                NotificationManager.IMPORTANCE_LOW,
            )
            ch.setShowBadge(false)
            ch.enableVibration(false)
            ch.setSound(null, null)
            manager.createNotificationChannel(ch)
        }
        val pmIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pending = pmIntent?.let {
            android.app.PendingIntent.getActivity(this, 0, it, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
        }
        val notification: Notification = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val b = Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("LearnLock is active")
                .setContentText("Protecting your focus by blocking selected apps")
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
            if (pending != null) b.setContentIntent(pending)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            b.build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
                .setContentTitle("LearnLock is active")
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setOngoing(true)
                .build()
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    override fun onDestroy() {
        handler.removeCallbacks(pollRunnable)
        isRunning = false
        try { handlerThread.quitSafely() } catch (_: Exception) {}
        super.onDestroy()
        try {
            val locked = NativeBridge.lockedPackages(this)
            if (locked.isNotEmpty()) {
                Log.i(TAG, "onDestroy with locked=$locked — scheduling restart via AlarmManager")
                scheduleRestart(this)
            }
        } catch (e: Exception) {
            Log.w(TAG, "onDestroy schedule failed", e)
        }
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        Log.i(TAG, "onTaskRemoved — swipe from recents — scheduling restart")
        try {
            val locked = NativeBridge.lockedPackages(this)
            if (locked.isNotEmpty()) {
                // Stop current instance then alarm will revive; also try immediate start
                // with overlay bridge if allowed (MIUI sometimes allows immediate).
                try { start(this) } catch (_: Exception) {}
                scheduleRestart(this)
            }
        } catch (e: Exception) {
            Log.w(TAG, "onTaskRemoved schedule failed", e)
        }
    }

    private fun scheduleRestart(context: Context) {
        try {
            val am = context.getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
            val intent = Intent(context, MonitorService::class.java)
            val pi = android.app.PendingIntent.getForegroundService(
                context, 9001, intent,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
            )
            val triggerAt = System.currentTimeMillis() + 1500L
            try {
                am.setAndAllowWhileIdle(android.app.AlarmManager.RTC_WAKEUP, triggerAt, pi)
                Log.i(TAG, "AlarmManager restart scheduled at $triggerAt")
            } catch (e: Exception) {
                am.set(android.app.AlarmManager.RTC_WAKEUP, triggerAt, pi)
                Log.i(TAG, "AlarmManager fallback set at $triggerAt", e)
            }
        } catch (e: Exception) {
            Log.w(TAG, "scheduleRestart failed", e)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val TAG = "MonitorService"
        const val CHANNEL_ID = "learnlock_monitor"
        const val NOTIFICATION_ID = 1001
        const val ACTION_STOP = "com.learnlock.STOP"
        private const val POLL_INTERVAL_MS = 450L
        private const val DUPLICATE_LAUNCH_GUARD_MS = 1200L

        @Volatile
        var isRunning = false
            private set

        fun start(context: Context) {
            val appContext = context.applicationContext
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
                startWithOverlayBridge(appContext)
            } else {
                startInternal(appContext)
            }
        }

        // Android 15+: FGS-from-background is allowed only with SAW permission
        // AND a *currently visible* overlay window. Bridge with a 1px overlay,
        // start the service, remove the bridge once startForeground() ran.
        @Volatile
        private var bridgeView: android.view.View? = null
        private val bridgeLock = Any()

        private fun startWithOverlayBridge(context: Context) {
            try {
                synchronized(bridgeLock) {
                    if (bridgeView == null && Settings.canDrawOverlays(context)) {
                        val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
                        val view = android.view.View(context)
                        // 2x2 + NOT_TOUCH_MODAL considered visible on Android 15; 1x1 may be clipped on foldables
                        val params = WindowManager.LayoutParams(
                            2,
                            2,
                            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                            android.graphics.PixelFormat.TRANSLUCENT,
                        )
                        wm.addView(view, params)
                        bridgeView = view
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "overlay bridge failed", e)
            }
            startInternal(context)
            // Keep bridge for 4s — covers FGS start + LockActivity visible grace; synchronized removal
            Handler(Looper.getMainLooper()).postDelayed({ removeBridge() }, 4000L)
        }

        fun removeBridge() {
            synchronized(bridgeLock) {
                val view = bridgeView ?: return
                bridgeView = null
                try {
                    val wm = view.context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
                    wm.removeView(view)
                } catch (_: Exception) {
                }
            }
        }

        private fun startInternal(context: Context) {
            val intent = Intent(context, MonitorService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun updatePackages(context: Context) {
            if (!isRunning) {
                start(context)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, MonitorService::class.java).setAction(ACTION_STOP)
            context.startService(intent)
        }
    }
}
