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
            Log.i(TAG, "pollRunnable tick")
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
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM &&
                    bridgeView == null && Settings.canDrawOverlays(this)) {
                    try {
                        val wm = getSystemService(WINDOW_SERVICE) as WindowManager
                        val v = android.view.View(this)
                        val p = WindowManager.LayoutParams(
                            1, 1,
                            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                            android.graphics.PixelFormat.TRANSLUCENT,
                        )
                        wm.addView(v, p)
                        bridgeView = v
                        Handler(Looper.getMainLooper()).postDelayed({ removeBridge() }, 2500L)
                    } catch (e: Exception) {
                        Log.w(TAG, "onStart overlay bridge failed", e)
                    }
                }
                try {
                    startInForeground()
                    Log.i(TAG, "startInForeground success, posting poll")
                    removeBridge()
                } catch (e: Exception) {
                    // Android 14+/15: FGS start from background denied (no visible overlay)
                    // Don't crash — keep service alive only when app is foreground.
                    // It will be restarted when LearnLock comes to foreground.
                    val isFgsDenied = e is android.app.ForegroundServiceStartNotAllowedException ||
                        e.cause is android.app.ForegroundServiceStartNotAllowedException
                    if (isFgsDenied) {
                        Log.w(TAG, "FGS start denied from bg (Android 15 visible-overlay rule) — stopping", e)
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
        val remaining = if (unlockUntil > 0) (unlockUntil - System.currentTimeMillis()) / 1000 else 0L
        Log.i(TAG, "poll raw=$fgRaw locked=$locked isUnlocked=$unlocked remaining=${remaining}s visible=${LockActivity.visible}")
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
            Log.i(TAG, "expired for $foreground (was unlocked until $unlockUntil, now ${System.currentTimeMillis()}) -> will lock")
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
        lastLockLaunch[foreground] = now

        Log.i(TAG, "LOCK HIT: $foreground is locked & expired -> launching lock activity")
        val intent = LockActivity.createIntent(this, foreground)
        try {
            startActivity(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Failed to launch lock activity", e)
            // Clear guard so next poll retries immediately
            lastLockLaunch.remove(foreground)
        }
    }

    private fun startInForeground() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "App blocking",
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        val notification: Notification = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("LearnLock is active")
                .setContentText("Protecting your focus by blocking selected apps")
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setOngoing(true)
                .build()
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
        // If we still have locked apps, the service was killed (OEM/task clear).
        // Try to resurrect via START_STICKY — schedule a restart attempt.
        try {
            val locked = NativeBridge.lockedPackages(this)
            if (locked.isNotEmpty()) {
                Log.i(TAG, "onDestroy with locked=$locked — scheduling restart")
                val restart = Intent(this, MonitorService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(restart)
                } else {
                    startService(restart)
                }
            }
        } catch (_: Exception) {}
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        Log.i(TAG, "onTaskRemoved — trying to stay alive")
        // Keep START_STICKY alive: re-start if locked set non-empty
        try {
            val locked = NativeBridge.lockedPackages(this)
            if (locked.isNotEmpty()) {
                val restart = Intent(this, MonitorService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(restart)
                } else {
                    startService(restart)
                }
            }
        } catch (_: Exception) {}
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val TAG = "MonitorService"
        const val CHANNEL_ID = "learnlock_monitor"
        const val NOTIFICATION_ID = 1001
        const val ACTION_STOP = "com.learnlock.STOP"
        private const val POLL_INTERVAL_MS = 900L
        private const val DUPLICATE_LAUNCH_GUARD_MS = 1000L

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

        private fun startWithOverlayBridge(context: Context) {
            try {
                if (bridgeView == null && Settings.canDrawOverlays(context)) {
                    val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
                    val view = android.view.View(context)
                    val params = WindowManager.LayoutParams(
                        1,
                        1,
                        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                        WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                        android.graphics.PixelFormat.TRANSLUCENT,
                    )
                    wm.addView(view, params)
                    bridgeView = view
                }
            } catch (e: Exception) {
                Log.w(TAG, "overlay bridge failed", e)
            }
            startInternal(context)
            Handler(Looper.getMainLooper()).postDelayed({ removeBridge() }, 2000L)
        }

        fun removeBridge() {
            val view = bridgeView ?: return
            bridgeView = null
            try {
                val wm = view.context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
                wm.removeView(view)
            } catch (_: Exception) {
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
