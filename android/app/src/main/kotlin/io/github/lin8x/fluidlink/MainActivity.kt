package io.github.lin8x.fluidlink

import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = FlApp.engine(application)
    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Bridge.activity = this
        if (savedInstanceState == null) page(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        page(intent)
    }

    private fun page(i: Intent?) {
        val p = i?.getStringExtra("open") ?: return
        i.removeExtra("open")
        Bridge.openPage = p
        Events.send(mapOf("type" to "openPage"))
    }

    override fun onResume() {
        super.onResume()
        Bridge.activity = this
        Bridge.foreground = true
    }

    override fun onPause() {
        super.onPause()
        Bridge.foreground = false
    }

    override fun onDestroy() {
        if (Bridge.activity === this) Bridge.activity = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        Bridge.pendingPermission?.invoke()
        Bridge.pendingPermission = null
    }
}
