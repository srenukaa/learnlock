package com.learnlock.learnlock

import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity

class LockActivity : FlutterActivity() {

    override fun getInitialRoute(): String =
        "/lock?package=${intent.getStringExtra(EXTRA_PACKAGE) ?: ""}"

    override fun configureFlutterEngine(
        flutterEngine: io.flutter.embedding.engine.FlutterEngine,
    ) {
        super.configureFlutterEngine(flutterEngine)
        NativeBridge.register(
            flutterEngine.dartExecutor.binaryMessenger,
            applicationContext,
        )
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        android.util.Log.i("LockActivity", "onCreate package=${intent.getStringExtra(EXTRA_PACKAGE)}")
        visible = true
    }

    override fun onDestroy() {
        visible = false
        super.onDestroy()
    }

    companion object {
        const val EXTRA_PACKAGE = "package"

        @Volatile
        var visible = false
            private set

        fun createIntent(context: Context, packageName: String): Intent =
            Intent(context, LockActivity::class.java)
                .putExtra(EXTRA_PACKAGE, packageName)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
    }
}
