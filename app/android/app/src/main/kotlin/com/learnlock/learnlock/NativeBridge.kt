package com.learnlock.learnlock

import android.app.AppOpsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.util.Base64
import android.util.Log
import android.util.LruCache
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

object NativeBridge {
    const val CHANNEL = "com.learnlock/native"
    private const val PREFS = "learnlock_enforcement"
    private const val KEY_LOCKED = "locked_packages"
    private var activityRef: java.lang.ref.WeakReference<android.app.Activity>? = null

    // On-demand icon cache — avoids re-encoding same drawable.
    // ~96px PNG ~ 4-8KB each; 200 apps ~ 1.5MB, safe for memory.
    private val iconCache = object : LruCache<String, String>(100) {
        override fun sizeOf(key: String, value: String): Int = value.length / 1024 + 1
    }

    fun setActivity(activity: android.app.Activity?) {
        activityRef = if (activity != null) java.lang.ref.WeakReference(activity) else null
    }

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                handle(context, call, result)
            } catch (e: Exception) {
                result.error("NATIVE_ERROR", e.message, null)
            }
        }
    }

    fun lockedPackages(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return prefs.getStringSet(KEY_LOCKED, emptySet())?.toSet() ?: emptySet()
    }

    fun setLockedPackages(context: Context, packages: Set<String>) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.edit().putStringSet(KEY_LOCKED, packages).apply()
    }

    fun grantUnlock(context: Context, packageName: String, durationMs: Long) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        // Use elapsedRealtime for monotonic unlock — immune to wall-clock tamper
        val until = android.os.SystemClock.elapsedRealtime() + durationMs
        Log.i("NativeBridge", "grantUnlock $packageName durationMs=$durationMs untilElapsed=$until (${durationMs/1000}s)")
        prefs.edit().putLong("unlock_elapsed_$packageName", until).apply()
        // Migrate old wall-clock key to avoid stale forever-lock after update
        prefs.edit().remove("unlock_$packageName").apply()
        // Prune stale unlocks >7 days old (leaked keys)
        try {
            val all = prefs.all
            val nowElapsed = android.os.SystemClock.elapsedRealtime()
            for ((k, v) in all) {
                if (k.startsWith("unlock_elapsed_") && v is Long && v < nowElapsed - 7*24*60*60*1000L) {
                    prefs.edit().remove(k).apply()
                }
            }
        } catch (_: Exception) {}
    }

    fun unlockUntil(context: Context, packageName: String): Long {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val elapsed = prefs.getLong("unlock_elapsed_$packageName", 0L)
        if (elapsed != 0L) return elapsed
        // Legacy fallback: wall-clock key from old version — treat as already expired to force re-unlock
        val legacy = prefs.getLong("unlock_$packageName", 0L)
        if (legacy != 0L) {
            // legacy wall-clock — consider expired, clean up
            prefs.edit().remove("unlock_$packageName").apply()
        }
        return 0L
    }

    fun isUnlocked(context: Context, packageName: String): Boolean {
        val until = unlockUntil(context, packageName)
        if (until == 0L) return false
        val now = android.os.SystemClock.elapsedRealtime()
        val unlocked = until > now
        // v-level to avoid log spam every 900ms
        Log.v("NativeBridge", "isUnlocked $packageName until=$until now=$now unlocked=$unlocked remaining=${(until-now)/1000}s")
        return unlocked
    }

    fun isServiceRunning(context: Context): Boolean {
        // Check ActivityManager for MonitorService, plus our volatile flag
        if (MonitorService.isRunning) return true
        return try {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
            @Suppress("DEPRECATION")
            am.getRunningServices(Int.MAX_VALUE).any { it.service.className == MonitorService::class.java.name }
        } catch (_: Exception) {
            MonitorService.isRunning
        }
    }

    fun hasUsageAccess(context: Context): Boolean {
        val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = try {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                context.packageName,
            )
        } catch (_: Exception) {
            null
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    fun openUsageAccessSettings(context: Context) {
        context.startActivity(
            Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    fun canDrawOverlays(context: Context): Boolean = Settings.canDrawOverlays(context)

    fun openOverlaySettings(context: Context) {
        context.startActivity(
            Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:${context.packageName}"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    fun isIgnoringBatteryOptimizations(context: Context): Boolean {
        val pm = context.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
        return pm.isIgnoringBatteryOptimizations(context.packageName)
    }

    fun requestIgnoreBatteryOptimizations(context: Context) {
        // Direct request dialog first; some OEMs/emulators can't resolve it,
        // so fall back to the generic battery-optimization settings screen.
        try {
            context.startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    .setData(Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            return
        } catch (e: Exception) {
            Log.w("NativeBridge", "Direct battery exemption request failed, opening settings list", e)
        }
        try {
            context.startActivity(
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        } catch (e: Exception) {
            Log.e("NativeBridge", "Battery optimization settings unavailable", e)
            throw e
        }
    }

    fun hasNotificationPermission(context: Context): Boolean {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        val enabled = nm.areNotificationsEnabled()
        if (!enabled) return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return enabled
        val granted = context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (!granted) return false
        // Also check channel importance != NONE (Xiaomi BLOCKED)
        try {
            val ch = nm.getNotificationChannel(MonitorService.CHANNEL_ID)
            if (ch != null && ch.importance == android.app.NotificationManager.IMPORTANCE_NONE) return false
        } catch (_: Exception) {}
        return true
    }

    fun openNotificationSettings(context: Context) {
        try {
            context.startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        } catch (_: Exception) {
            try {
                context.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        .setData(Uri.parse("package:${context.packageName}"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } catch (_: Exception) {}
        }
    }

    fun requestNotificationPermission(activity: android.app.Activity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        try {
            activity.requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 1001)
        } catch (e: Exception) {
            Log.w("NativeBridge", "requestNotificationPermission failed, opening settings", e)
            openNotificationSettings(activity)
        }
    }

    private fun drawableToBase64(drawable: Drawable, targetPx: Int = 96): String? {
        return try {
            val width = if (drawable.intrinsicWidth > 0) drawable.intrinsicWidth else targetPx
            val height = if (drawable.intrinsicHeight > 0) drawable.intrinsicHeight else targetPx
            // Clamp to targetPx to keep payload small — adaptives can be 108dp.
            val w = width.coerceAtMost(targetPx * 2).coerceAtLeast(1)
            val h = height.coerceAtMost(targetPx * 2).coerceAtLeast(1)
            var bitmapIsOriginal = false
            val bitmap = when (drawable) {
                is BitmapDrawable -> {
                    val b = drawable.bitmap
                    if (b.width == w && b.height == h) {
                        bitmapIsOriginal = true
                        b
                    } else Bitmap.createScaledBitmap(b, w, h, true)
                }
                is AdaptiveIconDrawable -> {
                    val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    val c = Canvas(b)
                    drawable.setBounds(0, 0, w, h)
                    drawable.draw(c)
                    b
                }
                else -> {
                    val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    val c = Canvas(b)
                    drawable.setBounds(0, 0, w, h)
                    drawable.draw(c)
                    b
                }
            }
            // Ensure we have a correctly sized bitmap for encoding
            val scaled = if (bitmap.width != targetPx || bitmap.height != targetPx) {
                Bitmap.createScaledBitmap(bitmap, targetPx, targetPx, true)
            } else bitmap
            val out = ByteArrayOutputStream(targetPx * targetPx * 4)
            scaled.compress(Bitmap.CompressFormat.PNG, 100, out)
            val bytes = out.toByteArray()
            // Recycle only bitmaps we created — never recycle original BitmapDrawable bitmap
            if (scaled !== bitmap) {
                if (!bitmapIsOriginal) bitmap.recycle()
                scaled.recycle()
            } else {
                if (!bitmapIsOriginal) bitmap.recycle()
            }
            Base64.encodeToString(bytes, Base64.NO_WRAP)
        } catch (e: Exception) {
            Log.w("NativeBridge", "drawableToBase64 failed", e)
            null
        }
    }

    fun getAppIcon(context: Context, packageName: String): String? {
        if (packageName.isBlank()) return null
        iconCache.get(packageName)?.let { return it }
        return try {
            val pm = context.packageManager
            val drawable: Drawable = try {
                pm.getApplicationIcon(packageName)
            } catch (_: PackageManager.NameNotFoundException) {
                return null
            } catch (_: Exception) {
                // Fallback via ApplicationInfo
                val info = pm.getApplicationInfo(packageName, 0)
                info.loadIcon(pm)
            }
            val base64 = drawableToBase64(drawable, 96) ?: return null
            iconCache.put(packageName, base64)
            Log.d("NativeBridge", "getAppIcon $packageName ${base64.length} chars (cached)")
            base64
        } catch (e: Exception) {
            Log.w("NativeBridge", "getAppIcon failed for $packageName", e)
            null
        }
    }

    fun getInstalledApps(context: Context): List<Map<String, String>> {
        val pm = context.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val resolveInfos = try {
            pm.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
        } catch (_: Exception) {
            pm.queryIntentActivities(intent, 0)
        }
        val result = LinkedHashMap<String, Map<String, String>>()
        for (info in resolveInfos) {
            val activityInfo = info.activityInfo ?: continue
            val packageName = activityInfo.packageName ?: continue
            if (packageName == context.packageName) continue
            val label = try {
                info.loadLabel(pm).toString().ifBlank { packageName }
            } catch (_: Exception) {
                packageName
            }
            if (!result.containsKey(packageName)) {
                result[packageName] = mapOf("packageName" to packageName, "label" to label)
            }
        }
        // Merge any launchable packages missed by queryIntentActivities due to
        // visibility limits (e.g. WhatsApp on Vivo). Always supplement so the
        // user sees every app they can actually launch, including when
        // QUERY_ALL_PACKAGES is granted.
        try {
            for (app in pm.getInstalledApplications(PackageManager.GET_META_DATA)) {
                val packageName = app.packageName ?: continue
                if (result.containsKey(packageName)) continue
                if (packageName == context.packageName) continue
                // Only add if it has a launch intent - filters out non-launchable services
                if (pm.getLaunchIntentForPackage(packageName) == null) continue
                // Double-check visibility: skip if label is empty (system stub)
                val label = try { pm.getApplicationLabel(app).toString().ifBlank { packageName } } catch (_: Exception) { packageName }
                if (label.isBlank()) continue
                result[packageName] = mapOf("packageName" to packageName, "label" to label)
            }
        } catch (e: Exception) {
            Log.w("NativeBridge", "Installed app fallback merge failed", e)
        }
        Log.d("NativeBridge", "getInstalledApps: found ${result.size} launchable apps")
        return result.values.sortedBy { it["label"]?.lowercase() ?: "" }
    }

    fun launchApp(context: Context, packageName: String) {
        val pm = context.packageManager
        val intent = pm.getLaunchIntentForPackage(packageName) ?: return
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        context.startActivity(intent)
    }

    fun goHome(context: Context) {
        context.startActivity(
            Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_HOME)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    fun getLockedUsageTodayMinutes(context: Context): Int {
        if (!hasUsageAccess(context)) return 0
        val start = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 0)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
        }.timeInMillis
        val usage = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val locked = lockedPackages(context)
        val totalMs = try {
            usage.queryAndAggregateUsageStats(start, System.currentTimeMillis())
                .filterKeys { locked.contains(it) }
                .values.sumOf { it.totalTimeInForeground }
        } catch (_: Exception) { 0L }
        return (totalMs / 60000L).toInt()
    }

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getInstalledApps" -> result.success(getInstalledApps(context))
            "getAppIcon" -> {
                val pkg = call.argument<String>("packageName") ?: ""
                result.success(getAppIcon(context, pkg))
            }
            "hasUsageAccess" -> result.success(hasUsageAccess(context))
            "openUsageAccessSettings" -> {
                openUsageAccessSettings(context)
                result.success(null)
            }
            "canDrawOverlays" -> result.success(canDrawOverlays(context))
            "openOverlaySettings" -> {
                openOverlaySettings(context)
                result.success(null)
            }
            "isIgnoringBatteryOptimizations" -> result.success(isIgnoringBatteryOptimizations(context))
            "requestIgnoreBatteryOptimizations" -> {
                requestIgnoreBatteryOptimizations(context)
                result.success(null)
            }
            "hasNotificationPermission" -> result.success(hasNotificationPermission(context))
            "requestNotificationPermission" -> {
                val act = activityRef?.get()
                if (act != null) requestNotificationPermission(act)
                else openNotificationSettings(context)
                result.success(null)
            }
            "openNotificationSettings" -> {
                openNotificationSettings(context)
                result.success(null)
            }
            "startMonitoring" -> {
                @Suppress("UNCHECKED_CAST")
                val packages = (call.argument<List<String>>("lockedPackages") ?: emptyList()).toSet()
                setLockedPackages(context, packages)
                MonitorService.start(context)
                result.success(null)
            }
            "setLockedPackages" -> {
                @Suppress("UNCHECKED_CAST")
                val packages = (call.argument<List<String>>("lockedPackages") ?: emptyList()).toSet()
                setLockedPackages(context, packages)
                MonitorService.updatePackages(context)
                result.success(null)
            }
            "grantUnlock" -> {
                val packageName = call.argument<String>("packageName") ?: ""
                val durationMs = (call.argument<Number>("durationMs") ?: 0L).toLong()
                grantUnlock(context, packageName, durationMs)
                result.success(null)
            }
            "isUnlocked" -> {
                val packageName = call.argument<String>("packageName") ?: ""
                result.success(isUnlocked(context, packageName))
            }
            "getUnlockUntil" -> {
                val packageName = call.argument<String>("packageName") ?: ""
                result.success(unlockUntil(context, packageName))
            }
            "isMonitoringActive" -> result.success(isServiceRunning(context))
            "getLockedUsageTodayMinutes" -> result.success(getLockedUsageTodayMinutes(context))
            "launchApp" -> {
                launchApp(context, call.argument<String>("packageName") ?: "")
                result.success(null)
            }
            "goHome" -> {
                goHome(context)
                result.success(null)
            }
            "dismissOverlay" -> {
                // Activity-based overlay (LockActivity): Dart also calls
                // SystemNavigator.pop(). For WindowManager overlays, remove
                // the view here: windowManager.removeView(overlayView).
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
