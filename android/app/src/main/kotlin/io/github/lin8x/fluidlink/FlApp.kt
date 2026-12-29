package io.github.lin8x.fluidlink

import android.app.Application
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Starts FluidLink's Dart side once per process and keeps it in a cached engine, so linked
 * computers can still reach the phone after the screen is closed (the [LinkService] keeps the
 * process alive). The activity only attaches its window to this engine.
 */
class FlApp : Application() {
    override fun onCreate() {
        super.onCreate()
        engine(this)
    }

    companion object {
        const val ENGINE = "fluidlink"

        fun engine(app: Application): FlutterEngine {
            FlutterEngineCache.getInstance().get(ENGINE)?.let { return it }
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(app)
            loader.ensureInitializationComplete(app, null)
            val e = FlutterEngine(app)
            Bridge(app, e).attach()
            ScreenPlayer(e).attach()
            e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            FlutterEngineCache.getInstance().put(ENGINE, e)
            return e
        }
    }
}
