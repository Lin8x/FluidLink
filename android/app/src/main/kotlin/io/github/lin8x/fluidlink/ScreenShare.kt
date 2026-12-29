package io.github.lin8x.fluidlink

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import java.io.File

/**
 * Sharing this phone's screen with one linked computer, using only what Android offers every
 * app: its screen capture prompt for the picture ([ScreenService]) and an accessibility service
 * for control ([ControlService]). No developer options.
 */
object ScreenShare {
    /** Asked for by a linked computer or by the person here, and not answered yet. */
    @Volatile var asking = false
    @Volatile var name = "your computer"
    @Volatile var maxSize = 1920
    @Volatile var bitRate = 8_000_000
    @Volatile var fps = 60
    @Volatile var keepAwake = true
    @Volatile var reason = ""

    private const val ASK_ID = 4785
    private const val CHANNEL = "screen"

    fun prefs(c: Context) = c.getSharedPreferences("fluidlink", Context.MODE_PRIVATE)!!

    /** Private to this app, so no other app can watch or control. */
    fun socketPath(c: Context): String = File(c.filesDir, "screen.sock").path

    fun state(): Map<String, Any?> = mapOf("type" to "screen", "sharing" to (ScreenService.instance != null), "control" to (ControlService.instance != null), "reason" to reason)

    fun changed() = Events.send(state())

    fun channel(c: Context): String {
        c.getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel(CHANNEL, "Screen sharing", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Asks before a linked computer sees this screen"
        })
        return CHANNEL
    }

    /** For "… can see your screen": it stays in the list, but never pops up over the screen. */
    fun quietChannel(c: Context): String {
        c.getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("screenOn", "Screen is shared", NotificationManager.IMPORTANCE_LOW).apply {
            description = "Shows who can see this screen, with a button to stop"
        })
        return "screenOn"
    }

    /** Asks the person: at once when Android lets FluidLink open a screen, else with a notification. */
    fun ask(c: Context, direct: Boolean) {
        asking = true
        reason = ""
        val i = Intent(c, ShareActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (direct || Bridge.foreground || ControlService.instance != null) {
            (Bridge.activity?.takeIf { Bridge.foreground } ?: ControlService.instance ?: c).startActivity(i)
            return
        }
        notify(c, "Show your screen on $name?", "Tap Show, then Share screen.", "Show", PendingIntent.getActivity(c, 11, i, PendingIntent.FLAG_IMMUTABLE), PendingIntent.getService(c, 12, Intent(c, ScreenService::class.java).setAction("deny"), PendingIntent.FLAG_IMMUTABLE))
    }

    private fun notify(c: Context, title: String, text: String, yes: String, go: PendingIntent, no: PendingIntent?) {
        val b = Notification.Builder(c, channel(c))
            .setSmallIcon(R.drawable.ic_stat_link)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(go)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_CALL)
            .setTimeoutAfter(90_000)
        if (no != null) b.addAction(Notification.Action.Builder(null, "Not now", no).build())
        b.addAction(Notification.Action.Builder(null, yes, go).build())
        c.getSystemService(NotificationManager::class.java).notify(ASK_ID, b.build())
    }

    fun clearAsk(c: Context) = c.getSystemService(NotificationManager::class.java).cancel(ASK_ID)

    fun denied() {
        asking = false
        reason = "declined"
        changed()
    }

    fun stop(c: Context, why: String) {
        clearAsk(c)
        asking = false
        ScreenService.instance?.finish(why)
    }

    // ---- control

    /** Offered by itself once; after "Just show the screen" only when asked for. */
    fun offerControl(c: Context) = ControlService.instance == null && !prefs(c).getBoolean("controlAsked", false)

    private fun controlIntent(c: Context) = Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP).putExtra("open", "control")

    /** From a screen the person is using. */
    fun openControl(c: Context) = c.startActivity(controlIntent(c))

    /** From the computer: Android only lets a notification open the page. */
    fun askControl(c: Context) {
        if (Bridge.foreground) {
            Bridge.openPage = "control"
            return Events.send(mapOf("type" to "openPage"))
        }
        notify(c, "Let $name click and type too?", "Tap to turn on one switch.", "Open", PendingIntent.getActivity(c, 13, controlIntent(c), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT), null)
    }
}
