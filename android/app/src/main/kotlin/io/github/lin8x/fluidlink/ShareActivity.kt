package io.github.lin8x.fluidlink

import android.app.Activity
import android.content.Intent
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle

/**
 * Shows Android's own "Share your screen?" prompt, which needs an activity, and starts
 * [ScreenService] when the person agrees. It has no screen of its own.
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) return
        ScreenShare.clearAsk(this)
        if (!ScreenShare.asking) return finish() // the computer stopped asking
        val m = getSystemService(MediaProjectionManager::class.java)
        val i = if (Build.VERSION.SDK_INT >= 34) m.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay()) else m.createScreenCaptureIntent()
        @Suppress("DEPRECATION")
        startActivityForResult(i, 1)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (resultCode == RESULT_OK && data != null && ScreenShare.asking) {
            startForegroundService(Intent(this, ScreenService::class.java).putExtra("data", data))
            // The first time, offer to let the computer click and type too.
            if (ScreenShare.offerControl(this)) ScreenShare.openControl(this)
        } else {
            ScreenShare.denied()
        }
        finish()
    }
}
