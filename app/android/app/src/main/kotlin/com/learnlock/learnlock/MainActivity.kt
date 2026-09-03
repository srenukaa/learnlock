package com.learnlock.learnlock

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeBridge.setActivity(this)
        NativeBridge.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1001) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == android.content.pm.PackageManager.PERMISSION_GRANTED
            android.util.Log.i("MainActivity", "POST_NOTIFICATIONS request result granted=$granted")
            if (granted) {
                try {
                    // Now we can safely start the monitor — notification will be visible
                    val locked = NativeBridge.lockedPackages(applicationContext)
                    if (locked.isNotEmpty()) MonitorService.start(applicationContext)
                } catch (_: Exception) {}
            }
        }
    }

    override fun onDestroy() {
        NativeBridge.setActivity(null)
        super.onDestroy()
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
