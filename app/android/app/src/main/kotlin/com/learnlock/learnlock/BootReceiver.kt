package com.learnlock.learnlock

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        Log.i("BootReceiver", "received ")
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == "android.intent.action.QUICKBOOT_POWERON") {
            val locked = NativeBridge.lockedPackages(context)
            if (locked.isNotEmpty()) {
                Log.i("BootReceiver", "locked not empty  — starting MonitorService")
                try {
                    MonitorService.start(context)
                } catch (e: Exception) {
                    Log.w("BootReceiver", "start failed", e)
                }
            } else {
                Log.i("BootReceiver", "no locked packages — skip start")
            }
        }
    }
}