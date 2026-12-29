package io.github.lin8x.fluidlink

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.nio.ByteBuffer

/**
 * Shows a linked computer's screen: VP9 frames from the Dart side (pc_view.dart) go through
 * Android's own decoder into a Flutter texture. One at a time.
 */
class ScreenPlayer(private val engine: FlutterEngine) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "fluidlink/player")
    private val main = Handler(Looper.getMainLooper())
    private val thread = HandlerThread("fluidlink-player").apply { start() }
    private val work = Handler(thread.looper)
    private var out: TextureRegistry.SurfaceProducer? = null
    private var width = 0
    private var height = 0

    // Only on the worker thread.
    private var codec: MediaCodec? = null
    private val waiting = ArrayDeque<ByteArray>()
    private val free = ArrayDeque<Int>()
    private var needFull = true
    private var clock = 0L
    private var failed = 0

    fun attach() = channel.setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> {
                width = call.argument<Int>("w") ?: 0
                height = call.argument<Int>("h") ?: 0
                val o = out ?: engine.renderer.createSurfaceProducer().also {
                    out = it
                    it.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
                        // Android takes the surface back while the app is hidden.
                        override fun onSurfaceAvailable() = start()
                        override fun onSurfaceCleanup() {
                            work.post { drop() }
                        }
                    })
                }
                o.setSize(width, height)
                Bridge.activity?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                start()
                result.success(o.id())
            }
            "frame" -> {
                val data = call.argument<ByteArray>("data") ?: ByteArray(0)
                val full = call.argument<Boolean>("full") ?: false
                work.post { frame(data, full) }
                result.success(null)
            }
            "close" -> {
                Bridge.activity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                val o = out
                out = null
                work.post {
                    drop()
                    main.post { o?.release() }
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start() {
        val surface = out?.surface ?: return
        val w = width
        val h = height
        work.post {
            drop()
            var c: MediaCodec? = null
            try {
                val all = decoders()
                c = MediaCodec.createByCodecName(all[failed % all.size])
                val low = Build.VERSION.SDK_INT >= 30 &&
                    c.codecInfo.getCapabilitiesForType(VP9).isFeatureSupported(MediaCodecInfo.CodecCapabilities.FEATURE_LowLatency)
                val format = MediaFormat.createVideoFormat(VP9, w, h).apply {
                    setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, maxOf(1 shl 20, w * h * 3 / 2))
                    setInteger(MediaFormat.KEY_PRIORITY, 0)
                    // Some decoders refuse to start with this instead of ignoring it.
                    if (low) setInteger(MediaFormat.KEY_LOW_LATENCY, 1)
                }
                codec = c
                c.setCallback(object : MediaCodec.Callback() {
                    override fun onInputBufferAvailable(mc: MediaCodec, i: Int) {
                        if (mc !== codec) return
                        free.addLast(i)
                        pump()
                    }

                    override fun onOutputBufferAvailable(mc: MediaCodec, i: Int, info: MediaCodec.BufferInfo) {
                        if (mc !== codec) return
                        try {
                            mc.releaseOutputBuffer(i, true)
                        } catch (_: IllegalStateException) {}
                    }

                    override fun onError(mc: MediaCodec, e: MediaCodec.CodecException) {
                        if (mc === codec) again()
                    }

                    override fun onOutputFormatChanged(mc: MediaCodec, f: MediaFormat) {}
                }, work)
                c.configure(format, surface, null, 0)
                c.start()
                main.post { channel.invokeMethod("reset", null) }
            } catch (e: Exception) {
                android.util.Log.w("FluidLink", "screen player: $e")
                if (codec == null) c?.release()
                again()
            }
        }
    }

    /** The one Android would pick first, then the others, in case that one doesn't work. */
    private fun decoders(): List<String> {
        val all = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
            .filter { i -> !i.isEncoder && i.supportedTypes.any { it.equals(VP9, true) } }.map { it.name }
        return all.ifEmpty { throw IllegalStateException("no VP9 decoder") }
    }

    private fun again() {
        drop()
        failed++
        main.postDelayed({ if (out != null) start() }, 300)
    }

    private fun frame(data: ByteArray, full: Boolean) {
        if (codec == null) return
        if (needFull && !full) return
        needFull = false
        waiting.addLast(data)
        pump()
    }

    private fun pump() {
        val c = codec ?: return
        while (waiting.isNotEmpty() && free.isNotEmpty()) {
            val data = waiting.removeFirst()
            val i = free.removeFirst()
            try {
                val b: ByteBuffer = c.getInputBuffer(i) ?: continue
                b.clear()
                b.put(data)
                clock += 16_000
                c.queueInputBuffer(i, 0, data.size, clock, 0)
            } catch (e: Exception) {
                android.util.Log.w("FluidLink", "screen player: $e")
                return again()
            }
        }
    }

    private fun drop() {
        val c = codec
        codec = null
        waiting.clear()
        free.clear()
        needFull = true
        try {
            c?.release()
        } catch (_: Exception) {}
    }

    private companion object {
        const val VP9 = "video/x-vnd.on2.vp9"
    }
}
