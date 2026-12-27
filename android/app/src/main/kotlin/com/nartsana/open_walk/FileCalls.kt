package com.nartsana.open_walk

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** System dialogs for saving and opening a file. */
object FileCalls : MethodChannel.MethodCallHandler {
    private const val SAVE = 7001
    private const val OPEN = 7002

    var activity: Activity? = null
    private var result: MethodChannel.Result? = null
    private var bytes: ByteArray? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val intent = when (call.method) {
            "save" -> {
                bytes = call.argument("bytes")
                Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .setType(call.argument("type"))
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
            }
            "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
            else -> return result.notImplemented()
        }
        this.result?.success(null) // a dialog that never answered
        this.result = result
        try {
            activity!!.startActivityForResult(
                intent.addCategory(Intent.CATEGORY_OPENABLE),
                if (call.method == "save") SAVE else OPEN)
        } catch (e: Exception) {
            this.result = null
            result.error("no_dialog", e.message, null)
        }
    }

    fun onActivityResult(activity: Activity, code: Int, status: Int, data: Intent?) {
        if (code != SAVE && code != OPEN) return
        val result = this.result ?: return
        val content = bytes
        this.result = null
        bytes = null
        val uri: Uri = data?.data.takeIf { status == Activity.RESULT_OK }
            ?: return result.success(null)
        val resolver = activity.applicationContext.contentResolver
        thread {
            val answer = runCatching<Any> {
                if (code == SAVE) {
                    resolver.openOutputStream(uri, "wt")!!.use { it.write(content!!) }
                    true
                } else {
                    resolver.openInputStream(uri)!!.use { it.readBytes() }
                }
            }
            Handler(Looper.getMainLooper()).post {
                answer.fold(
                    { result.success(it) },
                    { result.error("file", it.message, null) })
            }
        }
    }
}
