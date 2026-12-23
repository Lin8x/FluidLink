package io.github.lin8x.fluidlink

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/** Native events for the Dart side (notifications, texts, new photos, battery). */
object Events : EventChannel.StreamHandler {
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    fun send(m: Map<String, Any?>) {
        main.post {
            if (sink == null) android.util.Log.d("FluidLink", "event ${m["type"]} dropped: nobody listening")
            sink?.success(m)
        }
    }
}
