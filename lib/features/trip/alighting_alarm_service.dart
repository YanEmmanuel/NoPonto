import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Regra pura do Alerta de Desembarque (Modo Soneca):
/// dispara uma única vez quando faltam <= 2 paradas OU <= 400 metros pela via.
bool shouldTriggerAlightingAlarm({
  required int? stopsRemaining,
  required double? remainingMeters,
  required bool alreadyTriggered,
}) {
  if (alreadyTriggered) return false;
  final nearByStops = stopsRemaining != null && stopsRemaining <= 2;
  final nearByMeters = remainingMeters != null && remainingMeters <= 400.0;
  return nearByStops || nearByMeters;
}

/// Serviço de notificações e alarme de desembarque (Android + Linux desktop).
class AlightingAlarmService {
  AlightingAlarmService() : _plugin = FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const int _ongoingNotificationId = 1001;
  static const int _alarmNotificationId = 1002;

  Future<void> ensureInitialized() async {
    if (_initialized || kIsWeb) return;
    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Abrir NoPonto',
      );
      const settings = InitializationSettings(
        android: androidSettings,
        linux: linuxSettings,
      );
      await _plugin.initialize(settings);
      _initialized = true;
    } catch (_) {
      // Ambientes de teste / headless ignoram plugin nativo
    }
  }

  /// Atualiza a notificação fixa em andamento (cronômetro de integração + paradas restantes).
  Future<void> showOngoingTripNotification({
    required String routeShortNumber,
    required String destinationName,
    required int? stopsRemaining,
    required Duration remainingIntegration,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await ensureInitialized();
    if (!_initialized) return;

    final stopsText = stopsRemaining != null
        ? 'Faltam $stopsRemaining paradas'
        : 'Acompanhando viagem';
    final integMin = remainingIntegration.inMinutes;

    try {
      await _plugin.show(
        _ongoingNotificationId,
        'Linha $routeShortNumber → $destinationName',
        '$stopsText · Integração: $integMin min restantes',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'noponto_trip_ongoing',
            'Modo Viagem',
            channelDescription:
                'Acompanhamento contínuo da viagem e cronômetro de integração',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            silent: true,
          ),
        ),
      );
    } catch (_) {}
  }

  /// Dispara alarme sonoro/vibratório de desembarque (Modo Soneca / Fone de Ouvido).
  Future<void> triggerAlightingAlarm({
    required String routeShortNumber,
    required String destinationName,
    required int? stopsRemaining,
    required double? remainingMeters,
  }) async {
    try {
      await HapticFeedback.heavyImpact();
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}

    if (kIsWeb) return;
    await ensureInitialized();
    if (!_initialized) return;

    final detail = stopsRemaining != null && stopsRemaining > 0
        ? 'Faltam $stopsRemaining parada(s) para $destinationName!'
        : remainingMeters != null
            ? 'Você está a ${remainingMeters.round()}m de $destinationName!'
            : 'Prepare-se para descer em $destinationName!';

    try {
      await _plugin.show(
        _alarmNotificationId,
        '🔔 Hora de descer! (Linha $routeShortNumber)',
        detail,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'noponto_alighting_alarm',
            'Alerta de Desembarque',
            channelDescription:
                'Alarme sonoro e vibratório ao se aproximar do seu ponto',
            importance: Importance.max,
            priority: Priority.max,
            fullScreenIntent: true,
            enableVibration: true,
            playSound: true,
          ),
          linux: LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.critical,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> cancelAllTripNotifications() async {
    if (!_initialized || kIsWeb) return;
    try {
      await _plugin.cancel(_ongoingNotificationId);
      await _plugin.cancel(_alarmNotificationId);
    } catch (_) {}
  }
}
