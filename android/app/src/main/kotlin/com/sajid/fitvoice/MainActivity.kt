package com.sajid.fitvoice

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var activityTracker: ActivityTracker? = null
    private var widgetChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        activityTracker = ActivityTracker(this, messenger)
        widgetChannel = MethodChannel(messenger, "fitvoice/widget").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "launchRoute" -> result.success(takeRoute(intent))
                    "show" -> {
                        @Suppress("UNCHECKED_CAST")
                        WidgetData(this@MainActivity).save(call.arguments as Map<String, Any?>)
                        Widgets.refresh(this@MainActivity)
                        result.success(null)
                    }
                    "takeWater" -> result.success(WidgetData(this@MainActivity).takeWater())
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeRoute(intent)?.let { widgetChannel?.invokeMethod("open", it) }
    }

    /** Once only, or turning the phone would open the screen again. */
    private fun takeRoute(intent: Intent?): String? {
        val route = intent?.getStringExtra(ROUTE)
        intent?.removeExtra(ROUTE)
        return route
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (activityTracker?.onPermissionResult(requestCode, grantResults) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    companion object {
        const val ROUTE = "fitvoice.route"
    }
}
