package app.noponto.noponto

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class NextBusWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            try {
                val views = RemoteViews(context.packageName, R.layout.next_bus_widget).apply {
                    val stopName = widgetData.getString("widget_stop_name", "Parada favorita")
                    val bus1 = widgetData.getString("widget_bus_1", "Abra o NoPonto para sincronizar")
                    val bus2 = widgetData.getString("widget_bus_2", "")
                    val bus3 = widgetData.getString("widget_bus_3", "")
                    val updatedAt = widgetData.getString("widget_updated_at", "--:--")

                    setTextViewText(R.id.widget_stop_name, stopName)
                    setTextViewText(R.id.widget_bus_1, bus1)
                    setTextViewText(R.id.widget_bus_2, bus2)
                    setTextViewText(R.id.widget_bus_3, bus3)
                    setTextViewText(R.id.widget_updated_at, "Atualizado $updatedAt")
                }
                appWidgetManager.updateAppWidget(widgetId, views)
            } catch (_: Throwable) {
                // Nunca permite que erro no widget derrube o app principal
            }
        }
    }
}
