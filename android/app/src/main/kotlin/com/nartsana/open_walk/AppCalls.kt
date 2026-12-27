package com.nartsana.open_walk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Voice, one-time notifications, links and the version of the app. */
class AppCalls(private val context: Context) : MethodChannel.MethodCallHandler {
    private val voice = Voice(context)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "speak" -> voice.speak(call.argument("text")!!, call.argument("language")!!) {
                result.success(it)
            }
            "voiceStatus" -> voice.status(call.arguments as String) {
                result.success(mapOf("state" to it.state, "engine" to it.engine))
            }
            // The page of the speech program where voices are downloaded.
            "downloadVoice" -> {
                open(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)
                    .setPackage(call.arguments as String?)) || openVoiceSettings()
                result.success(null)
            }
            "installSpeech" -> {
                val id = "com.google.android.tts"
                open(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$id"))) ||
                    open(Intent(Intent.ACTION_VIEW,
                        Uri.parse("https://play.google.com/store/apps/details?id=$id")))
                result.success(null)
            }
            "voiceSettings" -> {
                openVoiceSettings()
                result.success(null)
            }
            "notify" -> {
                notify(call.argument("title")!!, call.argument("text")!!)
                result.success(null)
            }
            "openUrl" -> {
                open(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                result.success(null)
            }
            "version" -> result.success(
                context.packageManager.getPackageInfo(context.packageName, 0).versionName)
            "installed" -> {
                val info = context.packageManager.getPackageInfo(context.packageName, 0)
                @Suppress("DEPRECATION")
                result.success(mapOf(
                    "build" to info.versionCode,
                    "abis" to Build.SUPPORTED_ABIS.toList(),
                    "cache" to context.cacheDir.path))
            }
            "install" -> UpdateInstall.start(context, call.arguments as String) {
                result.success(it)
            }
            else -> result.notImplemented()
        }
    }

    private fun openVoiceSettings() = open(Intent("com.android.settings.TTS_SETTINGS"))

    /** Returns false if nothing on this phone can open it. */
    private fun open(intent: Intent): Boolean = try {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    @Suppress("DEPRECATION")
    private fun notify(title: String, text: String) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(
                "alerts", "Open Walk: goal", NotificationManager.IMPORTANCE_HIGH))
        }
        val builder =
            if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, "alerts")
            else Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        manager.notify(2, builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(
                context, 1,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .build())
    }
}
