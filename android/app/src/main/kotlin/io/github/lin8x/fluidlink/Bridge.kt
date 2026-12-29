package io.github.lin8x.fluidlink

import android.Manifest
import android.app.Activity
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaScannerConnection
import android.media.Ringtone
import android.media.RingtoneManager
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.provider.ContactsContract
import android.provider.MediaStore
import android.provider.Settings
import android.provider.Telephony
import android.telephony.SmsManager
import android.util.Size
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/**
 * Everything FluidLink asks Android for, behind one method channel ("fluidlink/native").
 * Slow work (MediaStore queries, thumbnails, icons) runs on a small thread pool and answers
 * on the main thread.
 */
class Bridge(private val app: Application, private val engine: FlutterEngine) : MethodChannel.MethodCallHandler {
    private val io = Executors.newFixedThreadPool(3)
    private val main = Handler(Looper.getMainLooper())
    private var ringtone: Ringtone? = null
    private var alarmVolume = -1

    fun attach() {
        // Android drops Wi-Fi broadcasts and multicast for apps without this lock, so without it
        // the phone can't hear computers announcing themselves (before the first link, too).
        try {
            (app.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager).createMulticastLock("fluidlink-discovery").apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Exception) {}
        MethodChannel(engine.dartExecutor.binaryMessenger, "fluidlink/native").setMethodCallHandler(this)
        EventChannel(engine.dartExecutor.binaryMessenger, "fluidlink/events").setStreamHandler(Events)
        watch()
    }

    /** New photos, texts and battery changes become events (no polling). */
    private fun watch() {
        val cr = app.contentResolver
        val photos = object : ContentObserver(main) {
            private var last = 0L
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                val now = System.currentTimeMillis()
                if (now - last < 1500) return
                last = now
                Events.send(mapOf("type" to "photo"))
            }
        }
        try {
            cr.registerContentObserver(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true, photos)
            cr.registerContentObserver(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, true, photos)
        } catch (_: Exception) {}
        try {
            cr.registerContentObserver(Telephony.Sms.CONTENT_URI, true, object : ContentObserver(main) {
                override fun onChange(selfChange: Boolean) = Events.send(mapOf("type" to "sms"))
            })
        } catch (_: Exception) {}
        app.registerReceiver(object : android.content.BroadcastReceiver() {
            private var lastLevel = -1
            private var lastCharging = false
            override fun onReceive(c: Context, i: Intent) {
                val level = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) * 100 / i.getIntExtra(BatteryManager.EXTRA_SCALE, 100).coerceAtLeast(1)
                val st = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
                val charging = st == BatteryManager.BATTERY_STATUS_CHARGING || st == BatteryManager.BATTERY_STATUS_FULL
                if (level != lastLevel || charging != lastCharging) {
                    lastLevel = level
                    lastCharging = charging
                    Events.send(mapOf("type" to "battery", "level" to level, "charging" to charging))
                }
            }
        }, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
    }

    private fun bg(result: MethodChannel.Result, f: () -> Any?) {
        io.execute {
            try {
                val v = f()
                main.post { result.success(v) }
            } catch (e: Exception) {
                main.post { result.error("native", e.message ?: e.toString(), null) }
            }
        }
    }

    /** Whether a fingerprint or face good enough for Android's "strong" class is set up. */
    private fun biometrics(): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        val m = app.getSystemService(android.hardware.biometrics.BiometricManager::class.java) ?: return false
        return m.canAuthenticate(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG) == android.hardware.biometrics.BiometricManager.BIOMETRIC_SUCCESS
    }

    /** Android's own fingerprint or face sheet. Answers true only when it matched. */
    private fun biometricPrompt(why: String, result: MethodChannel.Result) {
        val a = activity
        if (a == null || !biometrics() || Build.VERSION.SDK_INT < 30) return result.success(false)
        var answered = false
        fun answer(ok: Boolean) {
            if (!answered) {
                answered = true
                result.success(ok)
            }
        }
        android.hardware.biometrics.BiometricPrompt.Builder(a)
            .setTitle("Confirm it’s you")
            .setSubtitle(why)
            .setAllowedAuthenticators(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .setNegativeButton("Cancel", a.mainExecutor) { _, _ -> answer(false) }
            .build()
            .authenticate(android.os.CancellationSignal(), a.mainExecutor, object : android.hardware.biometrics.BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(r: android.hardware.biometrics.BiometricPrompt.AuthenticationResult?) = answer(true)
                override fun onAuthenticationError(code: Int, msg: CharSequence?) = answer(false)
            })
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "deviceInfo" -> result.success(deviceInfo())
                "storageRoot" -> result.success(Environment.getExternalStorageDirectory().absolutePath)
                "freeSpace" -> result.success(StatFs(call.argument<String>("path") ?: Environment.getExternalStorageDirectory().path).availableBytes)
                "battery" -> result.success(battery())
                "biometrics" -> result.success(biometrics())
                "biometricPrompt" -> biometricPrompt(call.argument<String>("why") ?: "", result)
                "permissions" -> result.success(permissions())
                "askPermission" -> askPermission(call.argument<String>("which") ?: "", result)
                "photos" -> bg(result) { photos(call.argument<Int>("offset") ?: 0, call.argument<Int>("limit") ?: 200) }
                "thumb" -> bg(result) { thumb(call.argument<String>("id") ?: "", call.argument<Int>("size") ?: 256) }
                "scan" -> {
                    MediaScannerConnection.scanFile(app, arrayOf(call.argument<String>("path")), null, null)
                    result.success(null)
                }
                "notifAccess" -> result.success(notifAccess())
                "notifs" -> result.success(NotifService.instance?.active() ?: emptyList<Any>())
                "notifReply" -> result.success(reply(call.argument<String>("key") ?: "", call.argument<String>("text") ?: ""))
                "notifDismiss" -> {
                    NotifService.instance?.cancelNotification(call.argument<String>("key"))
                    result.success(null)
                }
                "apps" -> bg(result) { apps() }
                "appIcon" -> bg(result) { appIcon(call.argument<String>("pkg") ?: "") }
                "smsThreads" -> bg(result) { smsThreads() }
                "smsMessages" -> bg(result) { smsMessages(call.argument<String>("thread") ?: "") }
                "smsSend" -> {
                    smsSend(call.argument<String>("to") ?: "", call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "getClip" -> result.success(getClip())
                "clipSensitive" -> result.success(clipSensitive())
                "setClipPicture" -> result.success(setClipPicture(call.argument<String>("path") ?: ""))
                "setClip" -> {
                    setClip(call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "ring" -> {
                    ring(call.argument<Boolean>("on") ?: true)
                    result.success(null)
                }
                "openUrl" -> {
                    openUrl(call.argument<String>("url") ?: "")
                    result.success(null)
                }
                "media" -> {
                    media(call.argument<String>("action") ?: "")
                    result.success(null)
                }
                "nowPlaying" -> result.success(nowPlaying())
                "startService" -> {
                    val text = call.argument<String>("text")
                    app.getSharedPreferences("fluidlink", Context.MODE_PRIVATE).edit().putBoolean("service", true).putString("serviceText", text).apply()
                    LinkService.start(app, text)
                    result.success(null)
                }
                "stopService" -> {
                    app.getSharedPreferences("fluidlink", Context.MODE_PRIVATE).edit().putBoolean("service", false).apply()
                    LinkService.stop(app)
                    result.success(null)
                }
                "screenState" -> result.success(ScreenShare.state())
                "screenSocket" -> result.success(ScreenShare.socketPath(app))
                "screenAsk" -> {
                    ScreenShare.name = call.argument<String>("name") ?: "your computer"
                    ScreenShare.maxSize = (call.argument<Int>("size") ?: 1920).coerceIn(480, 4096)
                    ScreenShare.bitRate = (call.argument<Int>("rate") ?: 8_000_000).coerceIn(500_000, 40_000_000)
                    ScreenShare.fps = (call.argument<Int>("fps") ?: 60).coerceIn(10, 120)
                    ScreenShare.keepAwake = call.argument<Boolean>("awake") ?: true
                    ScreenShare.ask(app, call.argument<Boolean>("direct") ?: false)
                    result.success(null)
                }
                "screenAttach" -> {
                    ScreenService.instance?.attach()
                    result.success(ScreenService.instance != null)
                }
                "screenStop" -> {
                    ScreenShare.stop(app, "stopped")
                    result.success(null)
                }
                "screenCopy" -> result.success(if (ScreenService.instance == null) null else ControlService.instance?.copy(call.argument<Boolean>("cut") ?: false))
                "controlAsk" -> {
                    ScreenShare.askControl(app)
                    result.success(null)
                }
                "controlLater" -> {
                    ScreenShare.prefs(app).edit().putBoolean("controlAsked", true).apply()
                    if (ScreenService.instance != null) activity?.moveTaskToBack(true)
                    result.success(null)
                }
                "controlSwitch" -> {
                    startSettings(ControlService.openSwitch(app))
                    result.success(null)
                }
                "controlOff" -> {
                    ControlService.instance?.disableSelf()
                    result.success(null)
                }
                "appInfo" -> {
                    startSettings(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${app.packageName}")))
                    result.success(null)
                }
                "openPage" -> {
                    result.success(openPage)
                    openPage = null
                }
                "installApk" -> {
                    installApk(call.argument<String>("path") ?: "")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("native", e.message ?: e.toString(), null)
        }
    }

    // ------------------------------------------------------------------ device

    private fun deviceInfo(): Map<String, Any?> {
        val name = try {
            Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME)
        } catch (_: Exception) {
            null
        }
        return mapOf(
            "model" to Build.MODEL,
            "manufacturer" to Build.MANUFACTURER,
            "sdk" to Build.VERSION.SDK_INT,
            "release" to Build.VERSION.RELEASE,
            "name" to (name ?: Build.MODEL),
            "tablet" to (app.resources.configuration.smallestScreenWidthDp >= 600),
            "abis" to Build.SUPPORTED_ABIS.toList(),
        )
    }

    private fun battery(): Map<String, Any?> {
        val i = app.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)) ?: return emptyMap()
        val level = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) * 100 / i.getIntExtra(BatteryManager.EXTRA_SCALE, 100).coerceAtLeast(1)
        val st = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        return mapOf("level" to level, "charging" to (st == BatteryManager.BATTERY_STATUS_CHARGING || st == BatteryManager.BATTERY_STATUS_FULL))
    }

    private fun granted(p: String) = app.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun filesAllowed() = if (Build.VERSION.SDK_INT >= 30) Environment.isExternalStorageManager() else granted(Manifest.permission.READ_EXTERNAL_STORAGE)

    private fun notifAccess(): Boolean {
        val flat = Settings.Secure.getString(app.contentResolver, "enabled_notification_listeners") ?: return false
        return flat.split(":").any { ComponentName.unflattenFromString(it)?.packageName == app.packageName }
    }

    private fun permissions(): Map<String, Boolean> = mapOf(
        "files" to filesAllowed(),
        "notifications" to notifAccess(),
        "sms" to (granted(Manifest.permission.READ_SMS) && granted(Manifest.permission.SEND_SMS)),
        "post" to (Build.VERSION.SDK_INT < 33 || granted(Manifest.permission.POST_NOTIFICATIONS)),
        "battery" to (app.getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(app.packageName) == true),
    )

    private fun startSettings(i: Intent) {
        val a = activity
        if (a != null) a.startActivity(i) else app.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun askPermission(which: String, result: MethodChannel.Result) {
        val a = activity
        when (which) {
            "files" -> {
                if (Build.VERSION.SDK_INT >= 30) {
                    startSettings(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:${app.packageName}")))
                    result.success(null)
                } else {
                    request(a, arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE), result)
                }
            }
            "notifications" -> {
                startSettings(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                result.success(null)
            }
            "sms" -> request(a, arrayOf(Manifest.permission.READ_SMS, Manifest.permission.SEND_SMS, Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_CONTACTS), result)
            "post" -> if (Build.VERSION.SDK_INT >= 33) request(a, arrayOf(Manifest.permission.POST_NOTIFICATIONS), result) else result.success(null)
            "battery" -> {
                startSettings(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${app.packageName}")))
                result.success(null)
            }
            else -> result.success(null)
        }
    }

    private fun request(a: Activity?, perms: Array<String>, result: MethodChannel.Result) {
        if (a == null) {
            result.success(null)
            return
        }
        pendingPermission = { result.success(null) }
        a.requestPermissions(perms, 47)
    }

    // ------------------------------------------------------------------ photos

    private fun photos(offset: Int, limit: Int): Map<String, Any?> {
        val uri = MediaStore.Files.getContentUri("external")
        val sel = "${MediaStore.Files.FileColumns.MEDIA_TYPE} IN (${MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE},${MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO})" +
            " AND ${MediaStore.MediaColumns.DATA} NOT LIKE '%/.FluidLink Trash/%'"
        val cols = arrayOf(
            MediaStore.Files.FileColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.DATA,
            MediaStore.MediaColumns.DATE_MODIFIED, MediaStore.MediaColumns.DATE_TAKEN, MediaStore.MediaColumns.SIZE,
            MediaStore.Files.FileColumns.MEDIA_TYPE, MediaStore.MediaColumns.WIDTH, MediaStore.MediaColumns.HEIGHT,
        )
        val cr = app.contentResolver
        val total = cr.query(uri, arrayOf(MediaStore.Files.FileColumns._ID), sel, null, null)?.use { it.count } ?: 0
        val args = Bundle().apply {
            putString(android.content.ContentResolver.QUERY_ARG_SQL_SELECTION, sel)
            putStringArray(android.content.ContentResolver.QUERY_ARG_SORT_COLUMNS, arrayOf(MediaStore.MediaColumns.DATE_MODIFIED))
            putInt(android.content.ContentResolver.QUERY_ARG_SORT_DIRECTION, android.content.ContentResolver.QUERY_SORT_DIRECTION_DESCENDING)
            putInt(android.content.ContentResolver.QUERY_ARG_LIMIT, limit)
            putInt(android.content.ContentResolver.QUERY_ARG_OFFSET, offset)
        }
        val items = ArrayList<Map<String, Any?>>()
        cr.query(uri, cols, args, null)?.use { c ->
            while (c.moveToNext()) {
                val taken = c.getLong(4)
                items.add(mapOf(
                    "id" to c.getLong(0).toString(),
                    "name" to c.getString(1),
                    "path" to c.getString(2),
                    "date" to (if (taken > 0) taken else c.getLong(3) * 1000),
                    "size" to c.getLong(5),
                    "video" to (c.getInt(6) == MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO),
                    "w" to c.getInt(7),
                    "h" to c.getInt(8),
                ))
            }
        }
        return mapOf("total" to total, "items" to items)
    }

    private fun thumb(id: String, size: Int): ByteArray? {
        val n = id.toLongOrNull() ?: return null
        val cr = app.contentResolver
        val bmp: Bitmap = if (Build.VERSION.SDK_INT >= 29) {
            // Thumbnails come from the image or video collection, not the generic files one.
            try {
                cr.loadThumbnail(ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, n), Size(size, size), null)
            } catch (_: Exception) {
                cr.loadThumbnail(ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, n), Size(size, size), null)
            }
        } else {
            @Suppress("DEPRECATION")
            MediaStore.Images.Thumbnails.getThumbnail(cr, n, MediaStore.Images.Thumbnails.MINI_KIND, null) ?: return null
        }
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 82, out)
        bmp.recycle()
        return out.toByteArray()
    }

    // ------------------------------------------------------------------ notifications

    private fun reply(key: String, text: String): Boolean {
        val sbn = NotifService.instance?.find(key) ?: throw IllegalStateException("That notification is gone")
        val action = sbn.notification.actions?.firstOrNull { a -> a.remoteInputs?.any { it.allowFreeFormInput } == true }
            ?: throw IllegalStateException("This notification can’t be answered")
        val intent = Intent().addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
        val bundle = Bundle()
        for (ri in action.remoteInputs) bundle.putCharSequence(ri.resultKey, text)
        RemoteInput.addResultsToIntent(action.remoteInputs, intent, bundle)
        action.actionIntent.send(app, 0, intent)
        return true
    }

    // ------------------------------------------------------------------ apps

    private fun apps(): List<Map<String, Any?>> {
        val pm = app.packageManager
        val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(i, 0)
            .filter { it.activityInfo.packageName != app.packageName }
            .distinctBy { it.activityInfo.packageName }
            .map { mapOf("pkg" to it.activityInfo.packageName, "name" to it.loadLabel(pm).toString()) }
    }

    private fun appIcon(pkg: String): ByteArray? {
        val d = try {
            app.packageManager.getApplicationIcon(pkg)
        } catch (_: Exception) {
            return null
        }
        val px = 128
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        d.setBounds(0, 0, px, px)
        d.draw(c)
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        bmp.recycle()
        return out.toByteArray()
    }

    // ------------------------------------------------------------------ texts

    private fun contactName(address: String, cache: MutableMap<String, String?>): String? {
        if (!granted(Manifest.permission.READ_CONTACTS) || address.isBlank()) return null
        return cache.getOrPut(address) {
            try {
                app.contentResolver.query(Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(address)), arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) c.getString(0) else null
                }
            } catch (_: Exception) {
                null
            }
        }
    }

    private fun smsThreads(): Map<String, Any?> {
        val fm = try {
            app.packageManager.getPackageInfo("org.fluidmessages", 0)
            true
        } catch (_: Exception) {
            false
        }
        if (!granted(Manifest.permission.READ_SMS)) return mapOf("access" to false, "threads" to emptyList<Any>(), "fluidMessages" to fm)
        val threads = LinkedHashMap<Long, MutableMap<String, Any?>>()
        val names = HashMap<String, String?>()
        app.contentResolver.query(Telephony.Sms.CONTENT_URI, arrayOf(Telephony.Sms.THREAD_ID, Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE, Telephony.Sms.READ, Telephony.Sms.TYPE), null, null, "${Telephony.Sms.DATE} DESC LIMIT 5000")?.use { c ->
            while (c.moveToNext()) {
                val tid = c.getLong(0)
                val t = threads[tid]
                if (t == null) {
                    val address = c.getString(1) ?: ""
                    threads[tid] = mutableMapOf("id" to tid.toString(), "address" to address, "name" to contactName(address, names), "snippet" to (c.getString(2) ?: ""), "date" to c.getLong(3), "unread" to (if (c.getInt(4) == 0 && c.getInt(5) == 1) 1 else 0))
                } else if (c.getInt(4) == 0 && c.getInt(5) == 1) {
                    t["unread"] = (t["unread"] as Int) + 1
                }
            }
        }
        return mapOf("access" to true, "threads" to threads.values.toList(), "fluidMessages" to fm)
    }

    private fun smsMessages(thread: String): List<Map<String, Any?>> {
        if (!granted(Manifest.permission.READ_SMS)) throw IllegalStateException("Texts aren’t allowed yet on the phone")
        val out = ArrayList<Map<String, Any?>>()
        app.contentResolver.query(Telephony.Sms.CONTENT_URI, arrayOf(Telephony.Sms._ID, Telephony.Sms.BODY, Telephony.Sms.DATE, Telephony.Sms.TYPE), "${Telephony.Sms.THREAD_ID} = ?", arrayOf(thread), "${Telephony.Sms.DATE} DESC LIMIT 300")?.use { c ->
            while (c.moveToNext()) {
                val type = c.getInt(3)
                out.add(mapOf("id" to c.getLong(0).toString(), "body" to c.getString(1), "date" to c.getLong(2), "out" to (type != Telephony.Sms.MESSAGE_TYPE_INBOX)))
            }
        }
        return out
    }

    private fun smsSend(to: String, text: String) {
        if (!granted(Manifest.permission.SEND_SMS)) throw IllegalStateException("Sending texts isn’t allowed yet on the phone")
        val sms = if (Build.VERSION.SDK_INT >= 31) app.getSystemService(SmsManager::class.java) else @Suppress("DEPRECATION") SmsManager.getDefault()
        val parts = sms.divideMessage(text)
        if (parts.size > 1) sms.sendMultipartTextMessage(to, null, parts, null, null) else sms.sendTextMessage(to, null, text, null, null)
    }

    // ------------------------------------------------------------------ clipboard, ring, links, media

    private fun getClip(): String? {
        val cm = app.getSystemService(ClipboardManager::class.java)
        // Android only shares the clipboard with the app in front.
        return try {
            cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(app)?.toString()
        } catch (_: Exception) {
            null
        }
    }

    /** Marked private (Android 13+), e.g. by a password manager: never sent. */
    private fun clipSensitive(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return false
        return try {
            app.getSystemService(ClipboardManager::class.java).primaryClipDescription?.extras?.getBoolean(android.content.ClipDescription.EXTRA_IS_SENSITIVE) == true
        } catch (_: Exception) {
            false
        }
    }

    /** A picture from a computer, on the phone's clipboard (shared through FluidLink's file provider). */
    private fun setClipPicture(path: String): Boolean {
        val src = File(path)
        if (!src.exists()) return false
        val dest = File(app.cacheDir, "clip-in.png")
        src.copyTo(dest, overwrite = true)
        val uri = FileProvider.getUriForFile(app, "${app.packageName}.files", dest)
        app.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newUri(app.contentResolver, "Picture", uri))
        return true
    }

    private fun setClip(text: String) {
        app.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("FluidLink", text))
    }

    private fun ring(on: Boolean) {
        val am = app.getSystemService(AudioManager::class.java)
        ringtone?.stop()
        ringtone = null
        if (!on) {
            if (alarmVolume >= 0) am.setStreamVolume(AudioManager.STREAM_ALARM, alarmVolume, 0)
            alarmVolume = -1
            return
        }
        if (alarmVolume < 0) alarmVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
        am.setStreamVolume(AudioManager.STREAM_ALARM, am.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0)
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        ringtone = RingtoneManager.getRingtone(app, uri)?.apply {
            audioAttributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
            if (Build.VERSION.SDK_INT >= 28) isLooping = true
            play()
        }
        // Stops by itself after a minute.
        main.postDelayed({ if (ringtone != null) ring(false) }, 60_000)
    }

    private fun openUrl(url: String) {
        val i = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val a = activity
        if (a != null && foreground) {
            a.startActivity(i)
            return
        }
        // Android doesn't let apps open things from the background: show a tap-to-open notification.
        val nm = app.getSystemService(NotificationManager::class.java)
        LinkService.notification(app, "") // makes sure the channel exists
        val pi = PendingIntent.getActivity(app, url.hashCode(), i, PendingIntent.FLAG_IMMUTABLE)
        nm.notify(url.hashCode(), Notification.Builder(app, LinkService.CHANNEL).setSmallIcon(R.drawable.ic_stat_link).setContentTitle("Link from your computer").setContentText(url).setContentIntent(pi).setAutoCancel(true).build())
    }

    private fun controller(): MediaController? = try {
        app.getSystemService(MediaSessionManager::class.java).getActiveSessions(ComponentName(app, NotifService::class.java)).firstOrNull()
    } catch (_: Exception) {
        null
    }

    private fun media(action: String) {
        val am = app.getSystemService(AudioManager::class.java)
        when (action) {
            "volup" -> am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, 0)
            "voldown" -> am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, 0)
            else -> {
                val c = controller()?.transportControls ?: throw IllegalStateException("Nothing is playing (or notification access is off)")
                when (action) {
                    "playpause" -> if (controller()?.playbackState?.state == PlaybackState.STATE_PLAYING) c.pause() else c.play()
                    "next" -> c.skipToNext()
                    "previous" -> c.skipToPrevious()
                }
            }
        }
    }

    private fun nowPlaying(): Map<String, Any?> {
        val c = controller() ?: return emptyMap()
        val m = c.metadata
        val label = try {
            app.packageManager.getApplicationLabel(app.packageManager.getApplicationInfo(c.packageName, 0)).toString()
        } catch (_: Exception) {
            c.packageName
        }
        return mapOf(
            "title" to m?.getString(android.media.MediaMetadata.METADATA_KEY_TITLE),
            "artist" to m?.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST),
            "app" to label,
            "playing" to (c.playbackState?.state == PlaybackState.STATE_PLAYING),
        )
    }

    private fun installApk(path: String) {
        val f = File(path)
        val dest = File(app.cacheDir, "update.apk")
        f.copyTo(dest, overwrite = true)
        val uri = FileProvider.getUriForFile(app, "${app.packageName}.files", dest)
        val i = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        startSettings(i)
    }

    companion object {
        @Volatile var activity: Activity? = null
        @Volatile var foreground = false
        /** A page Android was asked to open ("control"), until the Dart side takes it. */
        @Volatile var openPage: String? = null
        var pendingPermission: (() -> Unit)? = null
    }
}
