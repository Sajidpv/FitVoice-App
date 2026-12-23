package com.sajid.fitvoice

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.fitness.FitnessLocal
import com.google.android.gms.fitness.LocalRecordingClient
import com.google.android.gms.fitness.data.LocalDataType
import com.google.android.gms.fitness.data.LocalField
import com.google.android.gms.fitness.request.LocalDataReadRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.ZonedDateTime
import java.util.concurrent.TimeUnit

/** Today's steps for the widgets, without the app running. */
object StepReader {
    fun today(context: Context, done: (Int?) -> Unit) {
        val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED
        if (!allowed || WidgetData(context).stepGoal == 0) return done(null)
        try {
            val now = ZonedDateTime.now()
            val request = LocalDataReadRequest.Builder()
                .aggregate(LocalDataType.TYPE_STEP_COUNT_DELTA)
                .bucketByTime(1, TimeUnit.DAYS)
                .setTimeRange(
                    now.toLocalDate().atStartOfDay(now.zone).toEpochSecond(),
                    now.toEpochSecond(),
                    TimeUnit.SECONDS,
                )
                .build()
            FitnessLocal.getLocalRecordingClient(context).readData(request)
                .addOnSuccessListener { response ->
                    done(
                        response.buckets.flatMap { it.dataSets }.flatMap { it.dataPoints }
                            .sumOf { it.getValue(LocalField.FIELD_STEPS).asInt() },
                    )
                }
                .addOnFailureListener { done(null) }
        } catch (e: Exception) {
            done(null)
        }
    }
}

/**
 * The phone's own step sensor, two ways: a live counter for a walk the user
 * started, and Google Play services' on-device recording, which keeps counting
 * while the app is closed.
 */
class ActivityTracker(private val activity: Activity, messenger: BinaryMessenger) {
    private var pendingPermission: MethodChannel.Result? = null
    private val sensors = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val counter: Sensor? = sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)

    init {
        MethodChannel(messenger, "fitvoice/activity").setMethodCallHandler(::onCall)
        EventChannel(messenger, "fitvoice/steps").setStreamHandler(LiveSteps())
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(
                mapOf(
                    "allDay" to allDayAvailable(),
                    "live" to (counter != null),
                    "permission" to hasPermission(),
                ),
            )
            "requestPermission" -> requestPermission(result)
            "subscribe" -> withClient(result) { client ->
                client.subscribe(LocalDataType.TYPE_STEP_COUNT_DELTA)
                    .addOnSuccessListener { result.success(true) }
                    .addOnFailureListener { result.error("subscribe", it.message, null) }
            }
            "unsubscribe" -> withClient(result) { client ->
                client.unsubscribe(LocalDataType.TYPE_STEP_COUNT_DELTA)
                    .addOnSuccessListener { result.success(true) }
                    .addOnFailureListener { result.error("unsubscribe", it.message, null) }
            }
            "read" -> read(
                call.argument<Number>("from")!!.toLong(),
                call.argument<Number>("to")!!.toLong(),
                result,
            )
            "startSleep" -> SleepRecorder.start(activity) { result.success(it) }
            "stopSleep" -> SleepRecorder.stop(activity) { result.success(it) }
            "takeSleep" -> result.success(SleepRecorder.take(activity))
            else -> result.notImplemented()
        }
    }

    private fun allDayAvailable() = GoogleApiAvailability.getInstance()
        .isGooglePlayServicesAvailable(
            activity,
            LocalRecordingClient.LOCAL_RECORDING_CLIENT_MIN_VERSION_CODE,
        ) == ConnectionResult.SUCCESS

    private fun hasPermission() = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
        activity.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) ==
        PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) return result.success(true)
        pendingPermission?.success(false)
        pendingPermission = result
        activity.requestPermissions(
            arrayOf(Manifest.permission.ACTIVITY_RECOGNITION),
            PERMISSION_REQUEST,
        )
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        pendingPermission?.success(
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED,
        )
        pendingPermission = null
        return true
    }

    private fun withClient(
        result: MethodChannel.Result,
        block: (LocalRecordingClient) -> Unit,
    ) {
        if (!allDayAvailable() || !hasPermission()) {
            result.error("unavailable", "Step recording is not available", null)
            return
        }
        try {
            block(FitnessLocal.getLocalRecordingClient(activity))
        } catch (e: Exception) {
            result.error("client", e.message, null)
        }
    }

    /** Steps per minute between two epoch seconds, leaving out empty minutes. */
    private fun read(from: Long, to: Long, result: MethodChannel.Result) =
        withClient(result) { client ->
            val request = LocalDataReadRequest.Builder()
                .aggregate(LocalDataType.TYPE_STEP_COUNT_DELTA)
                .bucketByTime(1, TimeUnit.MINUTES)
                .setTimeRange(from, to, TimeUnit.SECONDS)
                .build()
            client.readData(request)
                .addOnSuccessListener { response ->
                    val minutes = mutableListOf<List<Long>>()
                    for (bucket in response.buckets) {
                        val steps = bucket.dataSets.flatMap { it.dataPoints }
                            .sumOf { it.getValue(LocalField.FIELD_STEPS).asInt() }
                        if (steps > 0) {
                            minutes += listOf(
                                bucket.getStartTime(TimeUnit.SECONDS),
                                steps.toLong(),
                            )
                        }
                    }
                    result.success(minutes)
                }
                .addOnFailureListener { result.error("read", it.message, null) }
        }

    /** Total steps since the phone started, so none are lost while the app is away. */
    private inner class LiveSteps : EventChannel.StreamHandler, SensorEventListener {
        private var sink: EventChannel.EventSink? = null

        override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
            sink = events
            if (counter == null || !hasPermission()) {
                events.error("unavailable", "No step sensor", null)
                return
            }
            sensors.registerListener(this, counter, SensorManager.SENSOR_DELAY_UI)
        }

        override fun onCancel(arguments: Any?) {
            sensors.unregisterListener(this)
            sink = null
        }

        override fun onSensorChanged(event: SensorEvent) {
            sink?.success(event.values[0].toLong())
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
    }

    private companion object {
        const val PERMISSION_REQUEST = 4711
    }
}
