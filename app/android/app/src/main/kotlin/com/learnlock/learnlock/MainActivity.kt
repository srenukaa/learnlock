package com.learnlock.learnlock

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeBridge.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
    }

    override fun onResume() {
        super.onResume()
        try {
            val locked = NativeBridge.lockedPackages(applicationContext)
            if (locked.isNotEmpty()) {
                android.util.Log.i("MainActivity", "onResume: restarting monitor for $locked")
                MonitorService.start(applicationContext)
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "onResume start failed", e)
        }
    }
}
