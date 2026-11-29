package io.github.ketandholakia.vanshvriksh

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the "where am I" channel used by the person form.
 *
 * Google Play Services is deliberately not used: an F-Droid build must stay
 * free software, so the single fix comes from the platform LocationManager.
 * A last-known fix younger than five minutes is returned straight away;
 * otherwise the network provider (falling back to GPS) is asked for one
 * update and a stale fix is used if nothing arrives in time.
 */
class MainActivity : FlutterActivity() {
    private var pendingLocationResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "currentLocation" -> startLocationRequest(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun startLocationRequest(result: MethodChannel.Result) {
        if (pendingLocationResult != null) {
            result.error("busy", "A location request is already running.", null)
            return
        }
        if (!hasCoarseLocationPermission()) {
            pendingLocationResult = result
            requestPermissions(
                arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION),
                PERMISSION_REQUEST,
            )
            return
        }
        deliverLocation(result)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        val result = pendingLocationResult ?: return
        pendingLocationResult = null

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        when {
            granted -> deliverLocation(result)
            // Still askable, so the user only said "not now".
            shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION) ->
                result.error("denied", "Location permission denied.", null)
            else ->
                result.error("deniedForever", "Location permission blocked.", null)
        }
    }

    private fun deliverLocation(result: MethodChannel.Result) {
        val manager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (manager == null) {
            result.error("unavailable", "Location service is not available.", null)
            return
        }
        if (!isAnyProviderEnabled(manager)) {
            result.error("disabled", "Location services are turned off.", null)
            return
        }

        val lastKnown = lastKnownLocation(manager)
        if (lastKnown != null && isFresh(lastKnown)) {
            result.success(locationPayload(lastKnown))
            return
        }
        requestSingleFix(manager, result, lastKnown)
    }

    private fun hasCoarseLocationPermission(): Boolean =
        checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    private fun isAnyProviderEnabled(manager: LocationManager): Boolean = try {
        manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ||
            manager.isProviderEnabled(LocationManager.GPS_PROVIDER)
    } catch (error: Exception) {
        false
    }

    private fun lastKnownLocation(manager: LocationManager): Location? {
        for (provider in listOf(LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)) {
            val location = try {
                manager.getLastKnownLocation(provider)
            } catch (error: SecurityException) {
                return null
            } catch (error: IllegalArgumentException) {
                null
            }
            if (location != null) return location
        }
        return null
    }

    private fun isFresh(location: Location): Boolean =
        System.currentTimeMillis() - location.time < FRESH_FIX_MILLIS

    private fun locationPayload(location: Location): Map<String, Double> =
        mapOf(
            "latitude" to location.latitude,
            "longitude" to location.longitude,
        )

    private fun requestSingleFix(
        manager: LocationManager,
        result: MethodChannel.Result,
        fallback: Location?,
    ) {
        val provider = when {
            isProviderEnabled(manager, LocationManager.NETWORK_PROVIDER) ->
                LocationManager.NETWORK_PROVIDER
            isProviderEnabled(manager, LocationManager.GPS_PROVIDER) ->
                LocationManager.GPS_PROVIDER
            else -> {
                result.error("disabled", "Location services are turned off.", null)
                return
            }
        }

        val handler = Handler(Looper.getMainLooper())
        var settled = false

        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                if (settled) return
                settled = true
                handler.removeCallbacksAndMessages(null)
                manager.removeUpdates(this)
                result.success(locationPayload(location))
            }
        }

        handler.postDelayed({
            if (settled) return@postDelayed
            settled = true
            manager.removeUpdates(listener)
            // A slightly old fix beats no place at all.
            if (fallback != null) {
                result.success(locationPayload(fallback))
            } else {
                result.error("timeout", "No location fix arrived in time.", null)
            }
        }, FIX_TIMEOUT_MILLIS)

        try {
            manager.requestLocationUpdates(
                provider,
                0L,
                0f,
                listener,
                Looper.getMainLooper(),
            )
        } catch (error: SecurityException) {
            settled = true
            handler.removeCallbacksAndMessages(null)
            result.error("denied", "Location permission denied.", null)
        } catch (error: IllegalArgumentException) {
            settled = true
            handler.removeCallbacksAndMessages(null)
            result.error("unavailable", "Location provider is not available.", null)
        }
    }

    private fun isProviderEnabled(manager: LocationManager, provider: String): Boolean =
        try {
            manager.isProviderEnabled(provider)
        } catch (error: Exception) {
            false
        }

    private companion object {
        const val LOCATION_CHANNEL =
            "io.github.ketandholakia.vanshvriksh/current_location"
        const val PERMISSION_REQUEST = 4711
        const val FIX_TIMEOUT_MILLIS = 20_000L
        const val FRESH_FIX_MILLIS = 5 * 60 * 1000L
    }
}
