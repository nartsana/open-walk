package com.nartsana.open_walk

import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel

/**
 * Sends GPS points without Google services and independently of the screen.
 * The argument is the interval between points in milliseconds.
 */
class GpsUpdates(context: Context) : EventChannel.StreamHandler, LocationListener {
    private val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        try {
            manager.requestLocationUpdates(
                LocationManager.GPS_PROVIDER, (arguments as Int).toLong(), 0f, this,
                Looper.getMainLooper())
        } catch (e: Exception) { // no permission or no GPS in the phone
            events.error("no_gps", e.message, null)
        }
    }

    override fun onCancel(arguments: Any?) {
        manager.removeUpdates(this)
        sink = null
    }

    override fun onLocationChanged(location: Location) {
        // The clock of the phone: the time from some GPS chips is wrong.
        val age = (SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos) / 1_000_000
        if (age > 30_000) return // an old place remembered by the phone
        sink?.success(
            listOf(
                location.latitude,
                location.longitude,
                if (location.hasAccuracy()) location.accuracy.toDouble() else 1000.0,
                System.currentTimeMillis() - age.coerceAtLeast(0),
                if (location.hasSpeed()) location.speed.toDouble() else 0.0,
                if (location.hasAltitude()) location.altitude else 0.0))
    }

    override fun onProviderDisabled(provider: String) {
        sink?.error("gps_off", "GPS is turned off", null)
    }

    override fun onProviderEnabled(provider: String) {}

    @Deprecated("Called by Android 9 and older")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
}
