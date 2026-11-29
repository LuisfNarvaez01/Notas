package dev.hilva.hilva

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class CaptureWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            updateWidget(context, manager, id)
        }
    }

    companion object {
        private const val PREFS = "hilva_widget"
        private const val KEY_COUNT = "active_count"

        fun setCount(context: Context, count: Int) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putInt(KEY_COUNT, count)
                .apply()
            updateAll(context)
        }

        fun incrementCount(context: Context) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val current = prefs.getInt(KEY_COUNT, -1)
            if (current >= 0) {
                prefs.edit().putInt(KEY_COUNT, current + 1).apply()
                updateAll(context)
            }
        }

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, CaptureWidget::class.java))
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(context: Context, manager: AppWidgetManager, id: Int) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val count = prefs.getInt(KEY_COUNT, -1)
            val view = RemoteViews(context.packageName, R.layout.capture_widget)
            val label = when {
                count < 0 -> "Captura rápida"
                count == 0 -> "Al día"
                count == 1 -> "1 pendiente"
                else -> "$count pendientes"
            }
            view.setTextViewText(R.id.widget_count, label)

            view.setOnClickPendingIntent(
                R.id.widget_btn_capture,
                actionPendingIntent(context, 101, "dev.hilva.CAPTURE")
            )
            view.setOnClickPendingIntent(
                R.id.widget_btn_voice,
                actionPendingIntent(context, 102, "dev.hilva.VOICE")
            )
            view.setOnClickPendingIntent(
                R.id.widget_btn_paste,
                actionPendingIntent(context, 103, "dev.hilva.PASTE")
            )
            manager.updateAppWidget(id, view)
        }

        private fun actionPendingIntent(context: Context, code: Int, action: String): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(
                context,
                code,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
    }
}
