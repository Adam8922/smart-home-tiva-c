package com.example.mobile_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var phoneBuzzer: PhoneBuzzer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val buzzer = PhoneBuzzer(applicationContext)
        phoneBuzzer = buzzer

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PHONE_BUZZER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        buzzer.start()
                        result.success(null)
                    }
                    "stop" -> {
                        buzzer.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        phoneBuzzer?.stop()
        phoneBuzzer = null
        super.onDestroy()
    }

    private companion object {
        // Must match PlatformPhoneBuzzer in lib/alerts/phone_buzzer.dart
        const val PHONE_BUZZER_CHANNEL = "smart_home/phone_buzzer"
    }
}
