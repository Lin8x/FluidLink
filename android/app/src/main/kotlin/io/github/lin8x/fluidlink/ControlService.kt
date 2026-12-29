package io.github.lin8x.fluidlink

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Path
import android.graphics.PathMeasure
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.provider.Settings
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
import java.io.DataInputStream
import kotlin.math.abs
import kotlin.math.hypot

/**
 * "FluidLink control": taps, scrolls and types for the linked computer the screen is shared
 * with. It only acts on what comes in through [ScreenService], so it does nothing while the
 * screen isn't shared. It doesn't listen to accessibility events.
 */
class ControlService : AccessibilityService() {
    // Its own thread, so a busy app never makes the finger stutter.
    private val thread = HandlerThread("control").apply { start() }
    private val h = Handler(thread.looper)

    override fun onServiceConnected() {
        instance = this
        ScreenShare.changed()
        // Turned on from FluidLink's own guide: leave the settings, it's done.
        if (System.currentTimeMillis() - guided < 5 * 60_000) {
            guided = 0
            Toast.makeText(this, "Control is on", Toast.LENGTH_LONG).show()
            performGlobalAction(GLOBAL_ACTION_HOME)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        instance = null
        ScreenShare.changed()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        thread.quitSafely()
        super.onDestroy()
    }

    fun act(f: ControlService.() -> Unit) {
        h.post {
            try {
                f()
            } catch (e: Exception) {
                android.util.Log.w("FluidLink", "control", e)
            }
        }
    }

    // ------------------------------------------------------------------ touch

    // One finger, followed live: each piece of the movement is a stroke that continues the last
    // one, and the next piece leaves when Android says the last one is done.
    private var stroke: GestureDescription.StrokeDescription? = null
    private var busy = false
    private var down = false
    private var atX = 0f
    private var atY = 0f
    private var toX = 0f
    private var toY = 0f
    private var lift = false
    private val trail = ArrayDeque<Triple<Long, Float, Float>>() // where the mouse just was
    private var wheelX = 0f
    private var wheelY = 0f
    private var wheelAtX = 0f
    private var wheelAtY = 0f

    /** [action]: 0 down, 1 up, 2 move, at ([x], [y]) as parts of the screen (0 to 1). */
    fun touch(action: Int, x: Float, y: Float) {
        val (w, h, _) = ScreenService.screen(this)
        val px = (x * w).coerceIn(0f, w - 1f)
        val py = (y * h).coerceIn(0f, h - 1f)
        val now = SystemClock.uptimeMillis()
        if (action == 0) trail.clear()
        trail.addLast(Triple(now, px, py))
        while (trail.size > 1 && now - trail.first().first > 100) trail.removeFirst()
        when (action) {
            0 -> {
                if (down) return
                down = true
                lift = false
                toX = px
                toY = py
                if (!busy) begin()
            }
            2 -> if (down) {
                toX = px
                toY = py
                if (!busy) next()
            }
            else -> if (down) {
                toX = px
                toY = py
                lift = true
                if (!busy) next()
            }
        }
    }

    /** The computer went away: never leave a finger on the screen. */
    fun release() = act {
        if (down) {
            lift = true
            if (!busy) next()
        }
        wheelX = 0f
        wheelY = 0f
    }

    private fun begin() {
        atX = toX
        atY = toY
        send(GestureDescription.StrokeDescription(line(atX, atY, atX, atY), 0, 1, true))
    }

    private fun next() {
        if (busy) return
        val s = stroke
        if (!down) return wheel()
        if (s == null) return begin()
        val moved = abs(toX - atX) + abs(toY - atY) >= 1f
        if (!moved && !lift) return
        val p = line(atX, atY, toX, toY)
        atX = toX
        atY = toY
        if (lift) {
            down = false
            lift = false
            send(s.continueStroke(p, 0, if (moved) lastPiece(p) else 1, false))
        } else {
            send(s.continueStroke(p, 0, 16, true))
        }
    }

    /** How long the last piece takes, so that letting go keeps the hand's speed: lists fly on. */
    private fun lastPiece(p: Path): Long {
        val (t0, x0, y0) = trail.firstOrNull() ?: return 16
        val (t1, x1, y1) = trail.last()
        val speed = hypot(x1 - x0, y1 - y0) / maxOf(1L, t1 - t0) // pixels a millisecond
        if (speed < .1f) return 16
        return (PathMeasure(p, false).length / speed).toLong().coerceIn(8, 90)
    }

    private fun send(s: GestureDescription.StrokeDescription) {
        stroke = if (s.willContinue()) s else null
        busy = true
        val ok = dispatchGesture(GestureDescription.Builder().addStroke(s).build(), object : GestureResultCallback() {
            override fun onCompleted(g: GestureDescription?) {
                busy = false
                next()
            }

            // The person touched the phone: they win.
            override fun onCancelled(g: GestureDescription?) {
                busy = false
                stroke = null
                down = false
                lift = false
            }
        }, h)
        if (!ok) {
            busy = false
            stroke = null
            down = false
            lift = false
        }
    }

    private fun line(x0: Float, y0: Float, x1: Float, y1: Float) = Path().apply {
        moveTo(x0, y0)
        lineTo(x1, y1)
    }

    /** The mouse wheel, as short swipes. [dx], [dy] in notches. */
    fun scroll(x: Float, y: Float, dx: Float, dy: Float) {
        val (w, h, _) = ScreenService.screen(this)
        wheelAtX = x * w
        wheelAtY = y * h
        wheelX += dx * w / 8
        wheelY += dy * h / 10
        if (!busy && !down) wheel()
    }

    private fun wheel() {
        if (busy || down || (abs(wheelX) < 1 && abs(wheelY) < 1)) return
        val (w, h, _) = ScreenService.screen(this)
        val dx = wheelX.coerceIn(-w * .6f, w * .6f)
        val dy = wheelY.coerceIn(-h * .5f, h * .5f)
        wheelX = 0f
        wheelY = 0f
        // Stay clear of the edges, where Android has gestures of its own.
        val x0 = wheelAtX.coerceIn(w * .1f + maxOf(0f, -dx), w * .9f - maxOf(0f, dx))
        val y0 = wheelAtY.coerceIn(h * .1f + maxOf(0f, -dy), h * .9f - maxOf(0f, dy))
        send(GestureDescription.StrokeDescription(line(x0, y0, x0 + dx, y0 + dy), 0, 120))
    }

    // ------------------------------------------------------------------ keys and text

    private fun focused(): AccessibilityNodeInfo? = findFocus(AccessibilityNodeInfo.FOCUS_INPUT)

    @SuppressLint("NewApi")
    fun type(text: String) {
        if (Build.VERSION.SDK_INT >= 33) {
            val ic = inputMethod?.currentInputConnection
            if (ic != null) return ic.commitText(text, 1, null)
        }
        edit { t, a, b -> t.substring(0, a) + text + t.substring(b) to a + text.length }
    }

    /** Android 12 and earlier: change the focused box's whole text. */
    private fun edit(f: (String, Int, Int) -> Pair<String, Int>) {
        val n = focused() ?: return
        if (!n.isEditable) return
        val old = if (Build.VERSION.SDK_INT >= 26 && n.isShowingHintText) "" else n.text?.toString() ?: ""
        var a = n.textSelectionStart
        var b = n.textSelectionEnd
        if (a < 0 || b < 0 || a > old.length || b > old.length) {
            a = old.length
            b = old.length
        }
        val (t, at) = f(old, minOf(a, b), maxOf(a, b))
        n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, t) })
        select(n, at, at)
    }

    private fun select(n: AccessibilityNodeInfo, a: Int, b: Int) = n.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, Bundle().apply {
        putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, a)
        putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, b)
    })

    fun key(action: Int, code: Int, repeat: Int, meta: Int) {
        val isDown = action == 0
        when (code) {
            KeyEvent.KEYCODE_HOME -> return global(isDown, GLOBAL_ACTION_HOME)
            KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE -> return global(isDown, GLOBAL_ACTION_BACK)
            KeyEvent.KEYCODE_APP_SWITCH -> return global(isDown, GLOBAL_ACTION_RECENTS)
            KeyEvent.KEYCODE_POWER -> return global(isDown, GLOBAL_ACTION_POWER_DIALOG)
            KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN -> {
                if (isDown) getSystemService(AudioManager::class.java).adjustSuggestedStreamVolume(if (code == KeyEvent.KEYCODE_VOLUME_UP) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER, AudioManager.USE_DEFAULT_STREAM_TYPE, AudioManager.FLAG_SHOW_UI)
                return
            }
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_MEDIA_NEXT, KeyEvent.KEYCODE_MEDIA_PREVIOUS -> return getSystemService(AudioManager::class.java).dispatchMediaKeyEvent(KeyEvent(action, code))
        }
        if (Build.VERSION.SDK_INT >= 33) {
            val ic = inputMethod?.currentInputConnection
            if (ic != null) {
                val now = android.os.SystemClock.uptimeMillis()
                return ic.sendKeyEvent(KeyEvent(now, now, action, code, repeat, meta))
            }
            if (isDown) {
                val g = when (code) {
                    KeyEvent.KEYCODE_DPAD_UP -> GLOBAL_ACTION_DPAD_UP
                    KeyEvent.KEYCODE_DPAD_DOWN -> GLOBAL_ACTION_DPAD_DOWN
                    KeyEvent.KEYCODE_DPAD_LEFT -> GLOBAL_ACTION_DPAD_LEFT
                    KeyEvent.KEYCODE_DPAD_RIGHT -> GLOBAL_ACTION_DPAD_RIGHT
                    KeyEvent.KEYCODE_ENTER -> GLOBAL_ACTION_DPAD_CENTER
                    else -> return
                }
                performGlobalAction(g)
            }
            return
        }
        if (!isDown) return
        when (code) {
            KeyEvent.KEYCODE_SPACE -> type(" ")
            KeyEvent.KEYCODE_ENTER -> {
                val n = focused() ?: return
                if (n.isMultiLine || Build.VERSION.SDK_INT < 30) type("\n") else n.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
            }
            KeyEvent.KEYCODE_DEL -> edit { t, a, b -> if (a != b) t.removeRange(a, b) to a else if (a > 0) t.offsetByCodePoints(a, -1).let { t.removeRange(it, a) to it } else t to a }
            KeyEvent.KEYCODE_FORWARD_DEL -> edit { t, a, b -> if (a != b) t.removeRange(a, b) to a else if (a < t.length) t.removeRange(a, t.offsetByCodePoints(a, 1)) to a else t to a }
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT -> {
                val n = focused() ?: return
                val at = n.textSelectionEnd + if (code == KeyEvent.KEYCODE_DPAD_LEFT) -1 else 1
                if (at in 0..(n.text?.length ?: 0)) select(n, at, at)
            }
            KeyEvent.KEYCODE_A -> if (meta and KeyEvent.META_CTRL_ON != 0) focused()?.let { select(it, 0, it.text?.length ?: 0) }
        }
    }

    private fun global(isDown: Boolean, a: Int) {
        if (isDown) performGlobalAction(a)
    }

    fun clipboard(text: String, paste: Boolean) {
        getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("FluidLink", text))
        if (paste) type(text)
    }

    /** The selected text, for Ctrl+C and Ctrl+X on the computer. Never from a password box. */
    fun copy(cut: Boolean): String? {
        val n = focused() ?: return null
        if (n.isPassword) return null
        val t = n.text?.toString() ?: return null
        val a = minOf(n.textSelectionStart, n.textSelectionEnd)
        val b = maxOf(n.textSelectionStart, n.textSelectionEnd)
        if (a < 0 || a == b || b > t.length) return null
        n.performAction(if (cut) AccessibilityNodeInfo.ACTION_CUT else AccessibilityNodeInfo.ACTION_COPY)
        return t.substring(a, b)
    }

    companion object {
        @Volatile var instance: ControlService? = null

        /** When FluidLink last sent the person to the switch. */
        @Volatile var guided = 0L

        /** The switch in Android's settings, scrolled to and lit up where Android supports it. */
        fun openSwitch(c: Context): android.content.Intent {
            guided = System.currentTimeMillis()
            val id = android.content.ComponentName(c, ControlService::class.java).flattenToString()
            return android.content.Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                .putExtra(":settings:fragment_args_key", id)
                .putExtra(":settings:show_fragment_args", Bundle().apply { putString(":settings:fragment_args_key", id) })
        }
    }
}

/** Reads what the computer sends: the same messages scrcpy uses (see `lib/mirror/scrcpy.dart`). */
object Control {
    fun read(d: DataInputStream, service: () -> ControlService?) {
        while (true) {
            val type = d.readUnsignedByte()
            // Always read the whole message, also while control is off, to stay in step.
            val f: (ControlService.() -> Unit)? = when (type) {
                0 -> {
                    val action = d.readUnsignedByte()
                    val code = d.readInt()
                    val repeat = d.readInt()
                    val meta = d.readInt();
                    { key(action, code, repeat, meta) }
                }
                1 -> {
                    val t = text(d);
                    { type(t) }
                }
                2 -> {
                    val action = d.readUnsignedByte()
                    d.readLong()
                    val x = d.readInt()
                    val y = d.readInt()
                    val w = d.readUnsignedShort().coerceAtLeast(1)
                    val h = d.readUnsignedShort().coerceAtLeast(1)
                    d.readUnsignedShort()
                    d.readInt()
                    d.readInt();
                    { touch(action, x.toFloat() / w, y.toFloat() / h) }
                }
                3 -> {
                    val x = d.readInt()
                    val y = d.readInt()
                    val w = d.readUnsignedShort().coerceAtLeast(1)
                    val h = d.readUnsignedShort().coerceAtLeast(1)
                    val dx = d.readShort() / 32767f * 16
                    val dy = d.readShort() / 32767f * 16
                    d.readInt();
                    { scroll(x.toFloat() / w, y.toFloat() / h, dx, dy) }
                }
                4 -> {
                    val down = d.readUnsignedByte() == 0;
                    { if (down) performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK) }
                }
                5 -> ({ performGlobalAction(AccessibilityService.GLOBAL_ACTION_NOTIFICATIONS) })
                6 -> ({ performGlobalAction(AccessibilityService.GLOBAL_ACTION_QUICK_SETTINGS) })
                9 -> {
                    d.readLong()
                    val paste = d.readUnsignedByte() == 1
                    val t = text(d);
                    { clipboard(t, paste) }
                }
                else -> throw IllegalStateException("message $type")
            }
            if (f != null) service()?.act(f)
        }
    }

    private fun text(d: DataInputStream): String {
        val n = d.readInt()
        if (n < 0 || n > 4 shl 20) throw IllegalStateException("text of $n bytes")
        return String(ByteArray(n).also { d.readFully(it) }, Charsets.UTF_8)
    }
}
