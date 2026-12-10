package com.Pinchukov.Snowflake

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * AppGallery's own rate window, for rate us (lib/rate_us), channel
 * snowflake/review (branch huawei; main uses in_app_review).
 *
 * The window belongs to AppGallery: there is no SDK for it, the game only
 * asks for it with an Intent, so it needs neither a dependency nor HMS Core,
 * only AppGallery 11.3.2.302 or later. AppGallery decides itself whether to
 * show it (a HUAWEI ID signed in, a few launches of the game lately) and
 * refuses a build not installed from it. The answer comes as a result code
 * in onActivityResult. A refusal is no error: false, and the game goes on.
 */
class AppGalleryReview(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var pending: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "request" -> request(result)
            else -> result.notImplemented()
        }
    }

    private fun request(result: MethodChannel.Result) {
        // The window already open: nothing to show a second time.
        if (pending != null) return result.success(false)
        val intent = Intent(REVIEW_ACTION).setPackage(APPGALLERY)
        try {
            pending = result
            activity.startActivityForResult(intent, REQUEST_REVIEW)
        } catch (e: Exception) {
            // No AppGallery on the phone (other makers): no window.
            pending = null
            result.success(false)
        }
    }

    /** True when it was the review window answering. */
    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_REVIEW) return false
        val result = pending ?: return true
        pending = null
        // Cancelled counts as shown: the player saw it and said no.
        result.success(resultCode == RATED || resultCode == COMMENTED || resultCode == CANCELLED)
        return true
    }

    private companion object {
        const val REQUEST_REVIEW = 8805
        const val REVIEW_ACTION = "com.huawei.appmarket.intent.action.guidecomment"
        const val APPGALLERY = "com.huawei.appmarket"

        // AppGallery's answers when the window was shown; any other means it
        // was not.
        const val RATED = 102
        const val COMMENTED = 103
        const val CANCELLED = 108
    }
}
