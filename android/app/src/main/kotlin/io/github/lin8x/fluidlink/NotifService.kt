package io.github.lin8x.fluidlink

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Sees the phone's notifications (only after the person allows notification access) and
 * passes them to FluidLink, which sends them only to computers allowed to see them.
 */
class NotifService : NotificationListenerService() {
    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val ok = worthSending(sbn)
        android.util.Log.d("FluidLink", "notification from ${sbn.packageName}: ${if (ok) "sent" else "skipped"}")
        if (!ok) return
        Events.send(toMap(sbn) + ("type" to "notif"))
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        Events.send(mapOf("type" to "notifGone", "key" to sbn.key))
    }

    private fun worthSending(sbn: StatusBarNotification): Boolean {
        if (sbn.packageName == packageName) return false
        val n = sbn.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        if (sbn.isOngoing && n.category != Notification.CATEGORY_CALL) return false
        val e = n.extras
        return !(e.getCharSequence(Notification.EXTRA_TITLE).isNullOrBlank() && e.getCharSequence(Notification.EXTRA_TEXT).isNullOrBlank())
    }

    fun toMap(sbn: StatusBarNotification): Map<String, Any?> {
        val n = sbn.notification
        val e = n.extras
        val reply = n.actions?.any { a -> a.remoteInputs?.any { it.allowFreeFormInput } == true } == true
        val label = try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(sbn.packageName, 0)).toString()
        } catch (_: Exception) {
            sbn.packageName
        }
        return mapOf(
            "key" to sbn.key,
            "pkg" to sbn.packageName,
            "app" to label,
            "title" to (e.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""),
            "text" to (e.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: e.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty(),
            "time" to sbn.postTime,
            "reply" to reply,
            "category" to n.category,
        )
    }

    fun active(): List<Map<String, Any?>> = try {
        activeNotifications.filter { worthSending(it) }.map { toMap(it) }
    } catch (_: Exception) {
        emptyList()
    }

    fun find(key: String): StatusBarNotification? = try {
        activeNotifications.firstOrNull { it.key == key }
    } catch (_: Exception) {
        null
    }

    companion object {
        @Volatile var instance: NotifService? = null
    }
}
