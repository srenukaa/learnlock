package com.learnlock.learnlock

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        Log.i("BootReceiver", "received $action")
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == "android.intent.action.QUICKBOOT_POWERON" ||
            action == Intent.ACTION_LOCKED_BOOT_COMPLETED) {
            // Use device-protected storage for direct-boot (before user unlocks, credential prefs empty)
            val deviceCtx = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N) {
                try { context.createDeviceProtectedStorageContext() } catch (_: Exception) { context }
            } else context
            val locked = try { NativeBridge.lockedPackages(deviceCtx) } catch (_: Exception) { NativeBridge.lockedPackages(context) }
            if (locked.isNotEmpty()) {
                Log.i("BootReceiver", "locked not empty $locked — scheduling MonitorService start (may defer until user unlocks)")
                try {
                    MonitorService.start(context)
                } catch (e: Exception) {
                    Log.w("BootReceiver", "start failed (deferring until app resume)", e)
                }
            } else {
                Log.i("BootReceiver", "no locked packages — skip start")
            }
        }
        if (action == Intent.ACTION_USER_UNLOCKED) {
            val locked = NativeBridge.lockedPackages(context)
            if (locked.isNotEmpty()) {
                Log.i("BootReceiver", "USER_UNLOCKED — starting MonitorService for $locked")
                try { MonitorService.start(context) } catch (e: Exception) { Log.w("BootReceiver", "user-unlocked start failed", e) }
            }
        }
    }
}