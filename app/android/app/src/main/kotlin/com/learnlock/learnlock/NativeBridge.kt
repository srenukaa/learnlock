package com.learnlock.learnlock

import android.app.AppOpsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

object NativeBridge {
    const val CHANNEL = "com.learnlock/native"
    private const val PREFS = "learnlock_enforcement"
    private const val KEY_LOCKED = "locked_packages"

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
        val until = System.currentTimeMillis() + durationMs
        Log.i("NativeBridge", "grantUnlock $packageName durationMs=$durationMs until=$until (${durationMs/1000}s)")
        prefs.edit().putLong("unlock_$packageName", until).apply()
        // Also force SharedPreferences to flush synchronously on this thread for immediate read
        try { prefs.edit().putLong("unlock_$packageName", until).commit() } catch (_: Exception) {}
    }

    fun unlockUntil(context: Context, packageName: String): Long {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return prefs.getLong("unlock_$packageName", 0L)
    }

    fun isUnlocked(context: Context, packageName: String): Boolean {
        val until = unlockUntil(context, packageName)
        val now = System.currentTimeMillis()
        val unlocked = until > now
        if (until != 0L) {
            Log.d("NativeBridge", "isUnlocked $packageName until=$until now=$now unlocked=$unlocked remaining=${(until-now)/1000}s")
        }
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
        context.startActivity(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                .setData(Uri.parse("package:${context.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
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
