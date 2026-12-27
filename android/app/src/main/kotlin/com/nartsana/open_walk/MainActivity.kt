package com.nartsana.open_walk

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "open_walk/steps")
            .setStreamHandler(StepCounter(applicationContext))
    }

    // On old Android versions the Back button closes the app and would stop
    // the recording. Hide the app instead, as the Home button does.
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }
}

/** Sends the number of steps since the phone was turned on. */
private class StepCounter(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val manager = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val sensor = manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (sensor == null ||
            !manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL)
        ) {
            events.error("no_sensor", "This phone has no step sensor", null)
            return
        }
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        sink?.success(event.values[0].toInt())
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}
}
