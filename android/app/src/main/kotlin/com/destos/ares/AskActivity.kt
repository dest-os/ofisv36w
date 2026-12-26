package com.destos.ares

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Launcher'dan gelen soruyu cihazdaki yerel modele sorar. */
class AskActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName(): String = "askMain"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ares/ask")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "question" -> result.success(intent.getStringExtra("ares_question") ?: "")
                    "answer" -> {
                        setResult(RESULT_OK, Intent().putExtra("ares_answer", call.arguments as? String))
                        result.success(null)
                        finish()
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
