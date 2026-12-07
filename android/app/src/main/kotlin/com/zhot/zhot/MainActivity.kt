package com.zhot.zhot

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        const val ACTION_QUICK_SEARCH = "com.zhot.app.ACTION_QUICK_SEARCH"
        private const val WIDGET_CHANNEL = "com.zhot.app/widget"
    }

    private var pendingQuickSearch: Boolean = false
    private var widgetChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action == ACTION_QUICK_SEARCH) {
            pendingQuickSearch = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
        widgetChannel?.setMethodCallHandler { call, result ->
            if (call.method == "consumePendingQuickSearch") {
                val shouldOpen = pendingQuickSearch
                pendingQuickSearch = false
                result.success(shouldOpen)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == ACTION_QUICK_SEARCH) {
            if (widgetChannel != null) {
                widgetChannel?.invokeMethod("openQuickSearch", null)
            } else {
                pendingQuickSearch = true
            }
        }
    }
}
