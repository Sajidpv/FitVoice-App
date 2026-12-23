package com.sajid.fitvoice

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate
import java.util.Locale

/** The numbers the widgets show, left here by the app. */
class WidgetData(context: Context) {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("home_widgets", Context.MODE_PRIVATE)
    private val today = LocalDate.now().toString()

    /** Yesterday's numbers are not today's. */
    private fun ofToday(key: String) =
        if (prefs.getString("day", null) == today) prefs.getInt(key, 0) else 0

    val steps get() = ofToday("steps")
    val stepGoal get() = prefs.getInt("stepGoal", 0)
    val activeMinutes get() = ofToday("activeMinutes")
    val waterGoal get() = prefs.getInt("waterGoal", 0)

    val knownWater get() = ofToday("water")

    /** What the app knows, plus what was added here since. */
    val water get() = ofToday("water") + prefs.getInt("$ADDED$today", 0)

    fun save(values: Map<String, Any?>) {
        val edit = prefs.edit().putString("day", values["day"] as String)
        for (key in listOf("steps", "stepGoal", "activeMinutes", "water", "waterGoal")) {
            edit.putInt(key, (values[key] as Number).toInt())
        }
        edit.apply()
    }

    fun addWater(millilitres: Int) {
        val key = "$ADDED$today"
        prefs.edit().putInt(key, prefs.getInt(key, 0) + millilitres).commit()
    }

    /** Hands added water to the app and counts it as known, in one write. */
    fun takeWater(): Map<String, Int> {
        val added = prefs.all.filterKeys { it.startsWith(ADDED) }
            .map { it.key.removePrefix(ADDED) to it.value as Int }.toMap()
        if (added.isEmpty()) return added
        val edit = prefs.edit()
        added.keys.forEach { edit.remove("$ADDED$it") }
        added[today]?.let {
            edit.putString("day", today).putInt("water", ofToday("water") + it)
        }
        edit.commit()
        return added
    }

    private companion object {
        const val ADDED = "added:"
    }
}

object Widgets {
    fun refresh(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for ((type, build) in listOf(
            TodayWidget::class.java to ::today,
            WaterWidget::class.java to ::water,
        )) {
            val ids = manager.getAppWidgetIds(ComponentName(context, type))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, build(context))
        }
    }

    private fun today(context: Context): RemoteViews {
        val data = WidgetData(context)
        val counts = data.stepGoal > 0
        return RemoteViews(context.packageName, R.layout.widget_today).apply {
            setViewVisibility(R.id.steps_row, if (counts) View.VISIBLE else View.GONE)
            setTextViewText(R.id.steps, "%,d steps".format(Locale.US, data.steps))
            setProgressBar(
                R.id.steps_bar,
                maxOf(1, data.stepGoal),
                minOf(data.steps, data.stepGoal),
                false,
            )
            setTextViewText(R.id.active, "${data.activeMinutes} active min")
            setTextViewText(R.id.water, waterText(data))
            setOnClickPendingIntent(R.id.root, open(context, "/", 1))
            setOnClickPendingIntent(R.id.walk, open(context, "/walk", 2))
            setOnClickPendingIntent(R.id.add_water, addWater(context))
        }
    }

    private fun water(context: Context): RemoteViews {
        val data = WidgetData(context)
        return RemoteViews(context.packageName, R.layout.widget_water).apply {
            setTextViewText(R.id.water, waterText(data))
            setProgressBar(
                R.id.water_bar,
                maxOf(1, data.waterGoal),
                minOf(data.water, data.waterGoal),
                false,
            )
            setViewVisibility(
                R.id.water_bar,
                if (data.waterGoal > 0) View.VISIBLE else View.GONE,
            )
            setOnClickPendingIntent(R.id.root, open(context, "/food", 3))
            setOnClickPendingIntent(R.id.add_water, addWater(context))
        }
    }

    private fun waterText(data: WidgetData): String {
        val drunk = "%.2f".format(Locale.US, data.water / 1000.0)
        if (data.waterGoal == 0) return "$drunk L water"
        return "$drunk of %.1f L water".format(Locale.US, data.waterGoal / 1000.0)
    }

    private fun open(context: Context, route: String, code: Int): PendingIntent =
        PendingIntent.getActivity(
            context,
            code,
            Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.ROUTE, route)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun addWater(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        4,
        Intent(context, AddWaterReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** Not exported, so only the widgets can send it. */
class AddWaterReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WidgetData(context).addWater(250)
        Widgets.refresh(context)
    }
}

/** Steps, active minutes and water, with buttons for a walk and a glass. */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        Widgets.refresh(context)
        // The phone counts steps while the app is closed; fetch the latest.
        val pending = goAsync()
        StepReader.today(context) { steps ->
            if (steps != null) {
                val data = WidgetData(context)
                data.save(
                    mapOf(
                        "day" to LocalDate.now().toString(),
                        "steps" to maxOf(steps, data.steps),
                        "stepGoal" to data.stepGoal,
                        "activeMinutes" to data.activeMinutes,
                        "water" to data.knownWater,
                        "waterGoal" to data.waterGoal,
                    ),
                )
                Widgets.refresh(context)
            }
            pending.finish()
        }
    }
}

class WaterWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        Widgets.refresh(context)
}
