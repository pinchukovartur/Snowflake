package com.Pinchukov.Snowflake

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val billing by lazy { HuaweiBilling(this) }
    private val review by lazy { AppGalleryReview(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        VideoWriter.attach(MethodChannel(messenger, "snowflake/video"))
        MethodChannel(messenger, "snowflake/iap").setMethodCallHandler(billing)
        MethodChannel(messenger, "snowflake/review").setMethodCallHandler(review)
    }

    @Deprecated("The Huawei payment sheet and AppGallery's rate window answer here")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (billing.onActivityResult(requestCode, data)) return
        if (review.onActivityResult(requestCode, resultCode)) return
        super.onActivityResult(requestCode, resultCode, data)
    }
}
