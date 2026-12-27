package com.nartsana.open_walk

import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        // The engine outlives the screen, so a walk is still recorded after the
        // app is swiped away, as long as WalkService keeps the process alive.
        private var engine: FlutterEngine? = null

        private fun engine(context: Context): FlutterEngine =
            engine ?: FlutterEngine(context).also {
                val messenger = it.dartExecutor.binaryMessenger
                EventChannel(messenger, "open_walk/steps").setStreamHandler(StepCounter(context))
                EventChannel(messenger, "open_walk/gps").setStreamHandler(GpsUpdates(context))
                MethodChannel(messenger, "open_walk/service")
                    .setMethodCallHandler(ServiceCalls(context))
                MethodChannel(messenger, "open_walk/app").setMethodCallHandler(AppCalls(context))
                MethodChannel(messenger, "open_walk/files").setMethodCallHandler(FileCalls)
                engine = it
            }
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine =
        engine(context.applicationContext)

    override fun shouldDestroyEngineWithHost() = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        FileCalls.activity = this
    }

    override fun onDestroy() {
        if (FileCalls.activity === this) FileCalls.activity = null
        super.onDestroy()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        FileCalls.onActivityResult(this, requestCode, resultCode, data)
    }

    override fun onStart() {
        super.onStart()
        WalkService.appVisible = true
    }

    override fun onStop() {
        WalkService.appVisible = false
        super.onStop()
    }

    // On old Android versions the Back button closes the app. Hide it instead,
    // as the Home button does.
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }
}
