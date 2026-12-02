import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../../core/utils/freshness_helper.dart';
import '../../data/models/transit_stop.dart';

/// Atualiza o Widget nativo da tela inicial do Android (`NextBusWidgetProvider`).
/// No Linux/Desktop/Web é no-op seguro.
class HomeWidgetUpdater {
  const HomeWidgetUpdater._();

  static const String _androidProviderName = 'NextBusWidgetProvider';

  static Future<void> syncFavoriteStopToWidget(TransitStop stop) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await HomeWidget.saveWidgetData<String>(
        'widget_stop_name',
        stop.displayLabel,
      );

      final top3 = stop.routes.take(3).toList();
      for (int i = 0; i < 3; i++) {
        if (i < top3.length) {
          final arrival = top3[i];
          final etaLabel = arrival.isLive
              ? FreshnessHelper.formatEtaMinutes(arrival.etaSeconds)
              : (arrival.scheduledDepartureTime != null
                  ? DateFormat('HH:mm')
                      .format(arrival.scheduledDepartureTime!.toLocal())
                  : '--');
          await HomeWidget.saveWidgetData<String>(
            'widget_bus_${i + 1}',
            '${arrival.shortNumber} · $etaLabel',
          );
        } else {
          await HomeWidget.saveWidgetData<String>('widget_bus_${i + 1}', '');
        }
      }

      await HomeWidget.saveWidgetData<String>(
        'widget_updated_at',
        DateFormat('HH:mm').format(DateTime.now()),
      );

      await HomeWidget.updateWidget(androidName: _androidProviderName);
    } catch (_) {
      // Widget opcional — nunca interrompe o fluxo principal
    }
  }
}
