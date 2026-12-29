package io.github.lin8x.fluidlink

import android.app.KeyguardManager
import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.net.LocalSocket
import android.net.LocalSocketAddress
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.PowerManager
import android.util.DisplayMetrics
import android.util.Log
import android.view.Display
import android.view.Surface
import java.io.DataInputStream
import java.io.OutputStream

/**
 * Captures the screen after the person agreed, and sends it as H.264 to FluidLink's own server
 * over a socket only this app can open. What the computer does comes back on the same socket.
 * One capture lives until someone stops it or the phone locks: the computer can lose its
 * connection for [GRACE] ms and come back without asking again.
 */
class ScreenService : Service() {
    private val thread = HandlerThread("fl-screen").apply { start() }
    private val h = Handler(thread.looper)
    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var encoder: Encoder? = null
    @Volatile private var socket: LocalSocket? = null
    private var awake: PowerManager.WakeLock? = null
    @Volatile private var done = false
    private var width = 0
    private var height = 0
    private val lonely = Runnable { finish("stopped") }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            "deny" -> {
                ScreenShare.clearAsk(this)
                ScreenShare.denied()
                if (instance == null) stopSelf()
                return START_NOT_STICKY
            }
            "stop" -> {
                finish("stopped")
                return START_NOT_STICKY
            }
        }
        val n = notification()
        if (Build.VERSION.SDK_INT >= 29) startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION) else startForeground(ID, n)
        @Suppress("DEPRECATION")
        val data = intent?.getParcelableExtra<Intent>("data")
        if (data == null || projection != null) {
            if (projection == null) stopSelf()
            return START_NOT_STICKY
        }
        try {
            val p = getSystemService(MediaProjectionManager::class.java).getMediaProjection(-1, data) ?: throw IllegalStateException("no projection")
            p.registerCallback(object : MediaProjection.Callback() {
                override fun onStop() {
                    val locked = getSystemService(KeyguardManager::class.java).isKeyguardLocked || !getSystemService(PowerManager::class.java).isInteractive
                    finish(if (locked) "locked" else "stopped")
                }
            }, h)
            projection = p
            done = false
            instance = this
            ScreenShare.asking = false
            if (ScreenShare.keepAwake) {
                @Suppress("DEPRECATION")
                awake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.SCREEN_DIM_WAKE_LOCK, "fluidlink:screen").apply { acquire(4 * 60 * 60 * 1000L) }
            }
            getSystemService(DisplayManager::class.java).registerDisplayListener(rotation, h)
            registerReceiver(off, IntentFilter(Intent.ACTION_SCREEN_OFF))
            h.postDelayed(lonely, GRACE)
            ScreenShare.changed()
        } catch (e: Exception) {
            Log.w(TAG, "capture", e)
            ScreenShare.denied()
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun notification(): Notification {
        val stop = PendingIntent.getService(this, 14, Intent(this, ScreenService::class.java).setAction("stop"), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, ScreenShare.quietChannel(this))
            .setSmallIcon(R.drawable.ic_stat_link)
            .setContentTitle("${ScreenShare.name} can see your screen")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, "Stop sharing", stop).build())
            .build()
    }

    /** Sharing ends with the screen, on every Android version (newer ones do it themselves). */
    private val off = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) = finish("locked")
    }

    private val rotation = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(id: Int) {}
        override fun onDisplayRemoved(id: Int) {}
        override fun onDisplayChanged(id: Int) {
            if (id != Display.DEFAULT_DISPLAY) return
            // Android can say this before the new size can be read here, and only says it once.
            h.removeCallbacks(turned)
            turned.run()
            h.postDelayed(turned, 300)
            h.postDelayed(turned, 1500)
        }
    }

    /** Starts the picture again when the screen has another shape than it. */
    private val turned = Runnable {
        if (done || socket == null) return@Runnable
        val (w, hh, _) = screen(this)
        if (w != width || hh != height) startEncoder()
    }

    override fun onConfigurationChanged(c: Configuration) {
        super.onConfigurationChanged(c)
        h.post(turned)
    }

    /** The computer is there: connect to FluidLink's server in this app and start the picture. */
    fun attach() {
        h.post {
            if (done) return@post
            detach()
            try {
                val s = LocalSocket()
                s.connect(LocalSocketAddress(ScreenShare.socketPath(this), LocalSocketAddress.Namespace.FILESYSTEM))
                socket = s
                h.removeCallbacks(lonely)
                startEncoder()
                Thread({ readControl(s) }, "fl-control").start()
            } catch (e: Exception) {
                Log.w(TAG, "attach", e)
                gone(socket)
            }
        }
    }

    private fun readControl(s: LocalSocket) {
        try {
            Control.read(DataInputStream(s.inputStream.buffered())) { ControlService.instance }
        } catch (_: Exception) {
        }
        h.post { gone(s) }
    }

    /** This connection ended. Waits a little for the computer to come back. */
    private fun gone(s: LocalSocket?) {
        if (done || s !== socket) return
        detach()
        h.removeCallbacks(lonely)
        h.postDelayed(lonely, GRACE)
    }

    private fun detach() {
        val s = socket
        socket = null
        close(s)
        encoder?.stop()
        encoder = null
        display?.surface = null
        ControlService.instance?.release()
    }

    private fun close(s: LocalSocket?) {
        try {
            s?.shutdownInput()
        } catch (_: Exception) {}
        try {
            s?.shutdownOutput()
        } catch (_: Exception) {}
        try {
            s?.close()
        } catch (_: Exception) {}
    }

    private fun startEncoder() {
        val s = socket ?: return
        // Quiet, but its surface stays until Android draws to the new one. Taken away earlier, a
        // drawing can fail, and a screen that stands still isn't drawn again: no picture.
        var old = encoder
        old?.quiet()
        encoder = null
        val (sw, sh, dpi) = screen(this)
        width = sw
        height = sh
        var limit = ScreenShare.maxSize
        while (true) {
            // Some phones can't encode every size: try smaller ones.
            val f = minOf(1.0, limit.toDouble() / maxOf(sw, sh))
            val w = ((sw * f).toInt() and 15.inv()).coerceAtLeast(16)
            val hh = ((sh * f).toInt() and 15.inv()).coerceAtLeast(16)
            try {
                val e = Encoder(w, hh, ScreenShare.bitRate, ScreenShare.fps, s.outputStream) { h.post { gone(s) } }
                encoder = e
                e.start()
                val d = display
                if (d == null) {
                    display = projection!!.createVirtualDisplay("FluidLink", w, hh, dpi, DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, e.surface, null, h)
                } else {
                    d.resize(w, hh, dpi)
                    d.surface = e.surface
                }
                old?.stop()
                nudge(e, 5)
                return
            } catch (e: Exception) {
                encoder?.stop()
                encoder = null
                if (old != null) {
                    // Perhaps this phone has only one encoder: without the old one, then.
                    display?.surface = null
                    old.stop()
                    old = null
                    continue
                }
                Log.w(TAG, "encoder ${w}x$hh", e)
                // Without a display the capture itself is gone; a smaller picture won't help.
                if (e is SecurityException || limit <= 640) return finish("failed")
                limit = limit * 2 / 3
            }
        }
    }

    /** No picture yet: connecting the display again makes Android draw the screen once more. */
    private fun nudge(e: Encoder, times: Int) {
        h.postDelayed({
            if (done || encoder !== e || e.pictures || times == 0) return@postDelayed
            Log.d(TAG, "no picture yet, asking again")
            display?.surface = null
            display?.surface = e.surface
            nudge(e, times - 1)
        }, 400)
    }

    fun finish(why: String) {
        if (done) return
        done = true
        ScreenShare.reason = why
        instance = null
        // First, so a blocked write in the encoder ends.
        close(socket)
        h.post {
            detach()
            try {
                getSystemService(DisplayManager::class.java).unregisterDisplayListener(rotation)
            } catch (_: Exception) {}
            try {
                unregisterReceiver(off)
            } catch (_: Exception) {}
            display?.release()
            display = null
            try {
                projection?.stop()
            } catch (_: Exception) {}
            projection = null
            awake?.let { if (it.isHeld) it.release() }
            ScreenShare.changed()
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    override fun onDestroy() {
        finish("stopped")
        thread.quitSafely()
        super.onDestroy()
    }

    companion object {
        const val ID = 4784
        const val GRACE = 30_000L
        private const val TAG = "FluidLink"
        @Volatile var instance: ScreenService? = null

        /** The whole screen's size now (it turns with the phone), and its density. */
        fun screen(c: Context): Triple<Int, Int, Int> {
            val m = DisplayMetrics()
            @Suppress("DEPRECATION")
            c.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY).getRealMetrics(m)
            return Triple(m.widthPixels, m.heightPixels, m.densityDpi)
        }
    }
}

/** Android's hardware H.264 encoder, writing a raw stream (Annex B) to [out]. */
private class Encoder(w: Int, h: Int, rate: Int, fps: Int, private val out: OutputStream, private val lost: () -> Unit) {
    private val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
    val surface: Surface
    @Volatile private var stopped = false

    /** At least one picture came out. */
    @Volatile var pictures = false
        private set
    private var worker: Thread? = null

    init {
        try {
            val f = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, rate)
                setInteger(MediaFormat.KEY_FRAME_RATE, fps)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 10)
                // A still screen sends its last frame again, so the picture gets sharp.
                setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, 100_000)
                setFloat("max-fps-to-encoder", fps.toFloat())
                setInteger(MediaFormat.KEY_PRIORITY, 0)
            }
            codec.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            surface = codec.createInputSurface()
        } catch (e: Exception) {
            codec.release()
            throw e
        }
    }

    fun start() {
        codec.start()
        worker = Thread({ run() }, "fl-encoder").apply { start() }
    }

    private fun run() {
        val info = MediaCodec.BufferInfo()
        var buf = ByteArray(64 * 1024)
        try {
            while (!stopped) {
                val i = codec.dequeueOutputBuffer(info, 100_000)
                if (i < 0) continue
                val b = codec.getOutputBuffer(i)
                if (b != null && info.size > 0) {
                    if (buf.size < info.size + END.size) buf = ByteArray(info.size * 2 + END.size)
                    b.position(info.offset)
                    b.get(buf, 0, info.size)
                }
                var n = info.size
                if (n > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    pictures = true
                    END.copyInto(buf, n)
                    n += END.size
                }
                codec.releaseOutputBuffer(i, false)
                // Waits while the network is slow; the encoder then skips frames instead of queueing them.
                if (n > 0) out.write(buf, 0, n)
            }
        } catch (e: Exception) {
            if (!stopped) {
                Log.d("FluidLink", "encoder ended: $e")
                lost()
            }
        }
    }

    private companion object {
        /** "This picture is complete": otherwise a player waits for the next one before it shows it. */
        val END = byteArrayOf(0, 0, 0, 1, 9, 0xf0.toByte())
    }

    /** Nothing more is written; the surface can still be drawn to. */
    fun quiet() {
        stopped = true
        if (Thread.currentThread() !== worker) worker?.join(1500)
    }

    fun stop() {
        quiet()
        try {
            codec.stop()
        } catch (_: Exception) {}
        codec.release()
        surface.release()
    }
}
