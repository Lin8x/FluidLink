package io.github.lin8x.fluidlink

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder

/**
 * The ongoing "FluidLink · connected to …" notification. It keeps the process (and the
 * cached Flutter engine with FluidLink's server) alive so linked computers can reach the phone.
 * It also holds a multicast lock so nearby computers can find the phone.
 */
class LinkService : Service() {
    private var multicast: WifiManager.MulticastLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        FlApp.engine(application)
        multicast = (applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager).createMulticastLock("fluidlink").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val text = intent?.getStringExtra("text") ?: "Ready for your computers"
        val n = notification(this, text)
        if (Build.VERSION.SDK_INT >= 29) startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE) else startForeground(ID, n)
        return START_STICKY
    }

    override fun onDestroy() {
        multicast?.release()
        super.onDestroy()
    }

    companion object {
        const val ID = 4783
        const val CHANNEL = "link"

        fun notification(c: Context, text: String): Notification {
            val nm = c.getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Connection", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shows while FluidLink can be reached by your linked computers"
                setShowBadge(false)
            })
            val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)
            val send = PendingIntent.getActivity(c, 2, Intent(c, ClipActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)
            return Notification.Builder(c, CHANNEL)
                .addAction(Notification.Action.Builder(null, "Send clipboard", send).build())
                .setSmallIcon(R.drawable.ic_stat_link)
                .setContentTitle("FluidLink")
                .setContentText(text)
                .setContentIntent(open)
                .setOngoing(true)
                .setCategory(Notification.CATEGORY_SERVICE)
                .build()
        }

        fun start(c: Context, text: String?) {
            val i = Intent(c, LinkService::class.java).putExtra("text", text ?: "Ready for your computers")
            try {
                c.startForegroundService(i)
            } catch (_: Exception) {
                // Android may refuse to start it from the background; it starts with the app.
            }
        }

        fun stop(c: Context) {
            c.stopService(Intent(c, LinkService::class.java))
        }
    }
}
