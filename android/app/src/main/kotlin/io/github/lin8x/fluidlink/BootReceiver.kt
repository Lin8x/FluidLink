package io.github.lin8x.fluidlink

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** After a restart or an update, FluidLink comes back if it has linked devices. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences("fluidlink", Context.MODE_PRIVATE)
        if (prefs.getBoolean("service", false)) LinkService.start(context, prefs.getString("serviceText", null))
    }
}
