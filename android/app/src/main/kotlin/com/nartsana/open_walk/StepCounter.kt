package com.nartsana.open_walk

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel

/**
 * Sends pairs: steps since the phone was turned on, and the time of the event.
 * The argument is how long, in milliseconds, events may be held back to let the
 * phone sleep.
 */
class StepCounter(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    companion object {
        fun manager(context: Context) =
            context.getSystemService(Context.SENSOR_SERVICE) as SensorManager

        /** Prefers the sensor that is able to wake up a sleeping phone. */
        fun sensor(manager: SensorManager): Sensor? =
            manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER, true)
                ?: manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
    }

    private val manager = manager(context)
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val latencyUs = ((arguments as? Int) ?: 0) * 1000
        val sensor = sensor(manager)
        if (sensor == null || !manager.registerListener(
                this, sensor, SensorManager.SENSOR_DELAY_NORMAL, latencyUs)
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
        val age = (SystemClock.elapsedRealtimeNanos() - event.timestamp) / 1_000_000
        // Some phones count event time from another moment.
        val validAge = if (age in 0..86_400_000) age else 0
        sink?.success(listOf(event.values[0].toLong(), System.currentTimeMillis() - validAge))
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}
}
