package com.nartsana.open_walk

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import java.io.File
import kotlin.concurrent.thread

/** Hands a downloaded update over to Android, which asks the user to confirm. */
object UpdateInstall {
    private var done: ((String) -> Unit)? = null

    fun start(context: Context, path: String, answer: (String) -> Unit) {
        if (Build.VERSION.SDK_INT >= 26 && !context.packageManager.canRequestPackageInstalls()) {
            try {
                context.startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:${context.packageName}"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (e: Exception) {
                Log.w("OpenWalk", "No settings for installing", e)
            }
            return answer("permission")
        }
        done = answer
        thread {
            try {
                write(context, File(path))
            } catch (e: Exception) {
                Log.w("OpenWalk", "Cannot install the update", e)
                finish("failed")
            }
        }
    }

    private fun write(context: Context, file: File) {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(file.length())
        installer.openSession(installer.createSession(params)).use { session ->
            session.openWrite("app", 0, file.length()).use { out ->
                file.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            // Android adds its answer to this intent, so it must be mutable.
            val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
            session.commit(PendingIntent.getBroadcast(
                context, 2, Intent(context, UpdateReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or mutable).intentSender)
        }
    }

    fun finish(status: String) {
        Handler(Looper.getMainLooper()).post {
            done?.invoke(status)
            done = null
        }
    }
}

class UpdateReceiver : BroadcastReceiver() {
    @Suppress("DEPRECATION")
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            val question = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
            context.startActivity(question.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return
        }
        if (status != PackageInstaller.STATUS_SUCCESS) {
            Log.w("OpenWalk", "Update: " +
                intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
        }
        UpdateInstall.finish(
            if (status == PackageInstaller.STATUS_FAILURE_ABORTED) "cancelled" else "failed")
    }
}
