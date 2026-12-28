package io.github.lin8x.fluidlink

import android.app.Activity
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import java.io.File

/**
 * "Send clipboard" from the notification and the Quick Settings tile, and "Share › FluidLink".
 * Android lets only the app in front read the clipboard, so this invisible screen comes to the
 * front for a moment, reads it once it has focus, hands it to FluidLink and closes.
 */
class ClipActivity : Activity() {
    private var done = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        FlApp.engine(application)
        if (intent?.action == Intent.ACTION_SEND) {
            share(intent)
            finish()
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus || done) return
        done = true
        val cm = getSystemService(ClipboardManager::class.java)
        val clip = cm.primaryClip
        val desc = cm.primaryClipDescription
        val sensitive = Build.VERSION.SDK_INT >= 33 && desc?.extras?.getBoolean(ClipDescription.EXTRA_IS_SENSITIVE) == true
        val item = if (clip != null && clip.itemCount > 0) clip.getItemAt(0) else null
        val uri = item?.uri
        if (uri != null && (contentResolver.getType(uri) ?: "").startsWith("image/")) {
            Events.send(mapOf("type" to "sendClip", "path" to copy(uri), "sensitive" to sensitive))
        } else {
            Events.send(mapOf("type" to "sendClip", "text" to (item?.coerceToText(this)?.toString() ?: ""), "sensitive" to sensitive))
        }
        finish()
    }

    private fun share(i: Intent) {
        val text = i.getStringExtra(Intent.EXTRA_TEXT)
        @Suppress("DEPRECATION")
        val uri = if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java) else i.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        if (uri != null && (i.type ?: "").startsWith("image/")) {
            Events.send(mapOf("type" to "sendClip", "path" to copy(uri)))
        } else if (!text.isNullOrEmpty()) {
            Events.send(mapOf("type" to "sendClip", "text" to text))
        }
    }

    private fun copy(uri: Uri): String {
        val f = File(cacheDir, "clip-out.png")
        contentResolver.openInputStream(uri)?.use { input -> f.outputStream().use { input.copyTo(it) } }
        return f.absolutePath
    }
}
