package com.example.snowyclient

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.snowyclient/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPlatformInfo" -> result.success(mapOf(
                        "platform" to "android",
                        "androidRelease" to android.os.Build.VERSION.RELEASE,
                        "sdkInt" to android.os.Build.VERSION.SDK_INT,
                        "javaVersion" to System.getProperty("java.version"),
                        "javaHome" to System.getProperty("java.home")
                    ))
                    else -> result.notImplemented()
                }
            }
    }
}
