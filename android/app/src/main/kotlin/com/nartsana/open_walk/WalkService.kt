package com.nartsana.open_walk

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Shows the permanent notification and keeps the app running while a walk is
 * recorded or awaited. All the logic is in Dart (WalkRecorder).
 */
class WalkService : Service() {
    companion object {
        private const val CHANNEL = "walk"
        private const val NOTIFICATION_ID = 1

        var appVisible = false
        private var instance: WalkService? = null
        private var title = ""
        private var text = ""
        private var wakeLockNeeded = false

        // Android crashes an app that stops such a service before it has shown
        // its notification, so a stop requested too early is postponed.
        private var starting = false
        private var stopWhenStarted = false

        fun show(context: Context, title: String, text: String, wakeLock: Boolean): Boolean {
            this.title = title
            this.text = text
            wakeLockNeeded = wakeLock
            stopWhenStarted = false
            val running = instance
            // Android forbids starting such a service from the background, but
            // one that already runs may be updated.
            if (running != null && !appVisible) {
                running.refresh()
                return true
            }
            if (types(context) == 0) return false
            return try {
                val intent = Intent(context, WalkService::class.java)
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
                starting = true
                true
            } catch (e: Exception) {
                Log.w("OpenWalk", "Cannot start the service", e)
                false
            }
        }

        fun hide(context: Context) {
            if (starting) {
                stopWhenStarted = true
                return
            }
            context.stopService(Intent(context, WalkService::class.java))
        }

        /** Android 14+ allows only the types whose permissions are granted. */
        private fun types(context: Context): Int {
            fun granted(p: String) =
                context.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED
            var types = 0
            if (granted(Manifest.permission.ACCESS_COARSE_LOCATION) ||
                granted(Manifest.permission.ACCESS_FINE_LOCATION)
            ) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            if (Build.VERSION.SDK_INT >= 34) {
                if (granted(Manifest.permission.ACTIVITY_RECOGNITION)) {
                    types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH
                }
            } else if (types == 0) {
                types = ServiceInfo.FOREGROUND_SERVICE_TYPE_MANIFEST
            }
            return types
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        if (Build.VERSION.SDK_INT >= 26) {
            notifications().createNotificationChannel(
                NotificationChannel(CHANNEL, "Open Walk", NotificationManager.IMPORTANCE_LOW))
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIFICATION_ID, notification(), types(this))
            } else {
                startForeground(NOTIFICATION_ID, notification())
            }
            updateWakeLock()
        } catch (e: Exception) {
            Log.w("OpenWalk", "Cannot show the service", e)
            stopSelf()
        }
        starting = false
        if (stopWhenStarted) {
            stopWhenStarted = false
            stopSelf()
        }
        // If Android kills the app, the saved walk is restored on next launch.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        instance = null
        wakeLock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }

    private fun refresh() {
        notifications().notify(NOTIFICATION_ID, notification())
        updateWakeLock()
    }

    private fun notifications() =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    @Suppress("DEPRECATION")
    private fun notification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder =
            if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
            else Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        return builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .setShowWhen(false)
            .build()
    }

    // Held only while a walk is recorded and released with the service.
    @SuppressLint("WakelockTimeout")
    private fun updateWakeLock() {
        val lock = wakeLock ?: (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "OpenWalk:recording")
            .also { it.setReferenceCounted(false); wakeLock = it }
        if (wakeLockNeeded) lock.acquire() else if (lock.isHeld) lock.release()
    }
}

/** Commands from Dart. */
class ServiceCalls(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "show" -> result.success(
                WalkService.show(
                    context,
                    call.argument<String>("title") ?: "",
                    call.argument<String>("text") ?: "",
                    call.argument<Boolean>("wakeLock") ?: false))
            "hide" -> {
                WalkService.hide(context)
                result.success(null)
            }
            "stepSensor" -> {
                val sensor = StepCounter.sensor(StepCounter.manager(context))
                result.success(
                    if (sensor == null) "none" else if (sensor.isWakeUpSensor) "wakeUp" else "normal")
            }
            "batterySettings" -> {
                open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) ||
                    open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", context.packageName, null)))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun open(intent: Intent): Boolean = try {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }
}
