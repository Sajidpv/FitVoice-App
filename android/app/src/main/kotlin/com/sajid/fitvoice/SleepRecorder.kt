package com.sajid.fitvoice

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.SleepSegmentEvent
import com.google.android.gms.location.SleepSegmentRequest

/**
 * Nights of sleep, as estimated by Google Play services from the phone's
 * movement and light. They arrive while the app is closed and wait here.
 */
object SleepRecorder {
    private fun prefs(context: Context) =
        context.getSharedPreferences("sleep", Context.MODE_PRIVATE)

    @SuppressLint("MissingPermission") // checked on the first line
    fun start(context: Context, done: (Boolean) -> Unit) {
        if (!allowed(context)) return done(false)
        prefs(context).edit().putBoolean("on", true).apply()
        ActivityRecognition.getClient(context)
            .requestSleepSegmentUpdates(
                pending(context),
                SleepSegmentRequest(SleepSegmentRequest.SEGMENT_EVENTS_ONLY),
            )
            .addOnSuccessListener { done(true) }
            .addOnFailureListener { done(false) }
    }

    @SuppressLint("MissingPermission")
    fun stop(context: Context, done: (Boolean) -> Unit) {
        prefs(context).edit().putBoolean("on", false).apply()
        if (!allowed(context)) return done(true)
        ActivityRecognition.getClient(context)
            .removeSleepSegmentUpdates(pending(context))
            .addOnSuccessListener { done(true) }
            .addOnFailureListener { done(false) }
    }

    fun isOn(context: Context) = prefs(context).getBoolean("on", false)

    fun save(context: Context, nights: List<SleepSegmentEvent>) {
        val known = prefs(context).getStringSet("nights", emptySet())!!
        val added = nights
            .filter { it.status == SleepSegmentEvent.STATUS_SUCCESSFUL }
            .map { "${it.startTimeMillis}:${it.endTimeMillis}" }
        prefs(context).edit().putStringSet("nights", known + added).commit()
    }

    fun take(context: Context): List<List<Long>> {
        val nights = prefs(context).getStringSet("nights", emptySet())!!
        if (nights.isNotEmpty()) prefs(context).edit().remove("nights").commit()
        return nights.map { night -> night.split(":").map { it.toLong() } }
    }

    private fun allowed(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED

    /** Mutable because Play services writes the night into it. */
    private fun pending(context: Context): PendingIntent {
        val mutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        return PendingIntent.getBroadcast(
            context,
            5,
            Intent(context, SleepReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
    }
}

class SleepReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (SleepSegmentEvent.hasEvents(intent)) {
            SleepRecorder.save(context, SleepSegmentEvent.extractEvents(intent))
        }
    }
}

/** A restart forgets the request, so make it again. */
class SleepBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED || !SleepRecorder.isOn(context)) return
        val pending = goAsync()
        SleepRecorder.start(context.applicationContext) { pending.finish() }
    }
}
