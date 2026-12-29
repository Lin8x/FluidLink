package io.github.lin8x.fluidlink

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * "Find my phone": rings at full volume, even on silent, with a notification that says which
 * device is ringing it and stops it. Everything here runs on the main thread.
 */
object Ringer {
    private const val ID = 4786
    private const val CHANNEL = "ring"
    private const val LENGTH = 60_000L
    private val main = Handler(Looper.getMainLooper())
    private var ringtone: Ringtone? = null
    private var alarmVolume = -1
    private var ringing = false

    /** Rings, and answers whether the person can see the notification that stops it. */
    fun start(c: Context, name: String): Boolean {
        silence(c)
        ringing = true
        // First, so that there is a way to stop it whatever happens to the sound.
        val seen = notify(c, name)
        // Stops by itself after a minute.
        main.postDelayed({ stop(c) }, this, LENGTH)
        val am = c.getSystemService(AudioManager::class.java)
        alarmVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
        am.setStreamVolume(AudioManager.STREAM_ALARM, am.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0)
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        ringtone = RingtoneManager.getRingtone(c, uri)?.apply {
            audioAttributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
            if (Build.VERSION.SDK_INT >= 28) isLooping = true
            play()
        }
        return seen
    }

    fun stop(c: Context) {
        val was = ringing
        ringing = false
        silence(c)
        c.getSystemService(NotificationManager::class.java).cancel(ID)
        // The device that rang it closes its "is ringing" window.
        if (was) Events.send(mapOf("type" to "ring", "on" to false))
    }

    private fun silence(c: Context) {
        main.removeCallbacksAndMessages(this)
        ringtone?.stop()
        ringtone = null
        if (alarmVolume >= 0) c.getSystemService(AudioManager::class.java).setStreamVolume(AudioManager.STREAM_ALARM, alarmVolume, 0)
        alarmVolume = -1
    }

    /** Whether notifications from FluidLink, and the one for ringing, are allowed. */
    fun allowed(c: Context): Boolean {
        val nm = c.getSystemService(NotificationManager::class.java)
        return nm.areNotificationsEnabled() && nm.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun notify(c: Context, name: String): Boolean {
        val nm = c.getSystemService(NotificationManager::class.java)
        // High, so it pops up over other apps. No sound of its own: the phone is already ringing.
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Ringing", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Shows while a linked device rings this one, with a button to stop"
            setSound(null, null)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        })
        val stop = PendingIntent.getBroadcast(c, 21, Intent(c, RingStopReceiver::class.java), PendingIntent.FLAG_IMMUTABLE)
        nm.notify(
            ID,
            Notification.Builder(c, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_link)
                .setContentTitle("$name is ringing this device")
                .setContentText("Tap to stop")
                .setContentIntent(stop)
                .setDeleteIntent(stop) // newer Android lets people swipe ongoing ones away
                .addAction(Notification.Action.Builder(null, "Stop ringing", stop).build())
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setTimeoutAfter(LENGTH + 2_000) // if Android ends FluidLink meanwhile
                .build(),
        )
        return allowed(c)
    }
}

/** "Stop ringing" on the notification. */
class RingStopReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) = Ringer.stop(c.applicationContext)
}
