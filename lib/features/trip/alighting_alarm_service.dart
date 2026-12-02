import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../core/platform/native_android_bridge.dart';

bool shouldTriggerAlightingAlarm({
  required int? stopsRemaining,
  required double? remainingMeters,
  required bool alreadyTriggered,
  int stopThreshold = 2,
}) {
  if (alreadyTriggered) return false;
  final clampedStops = stopThreshold.clamp(1, 3);
  final distanceThreshold = clampedStops * 200.0;
  final nearByStops = stopsRemaining != null && stopsRemaining <= clampedStops;
  final nearByMeters =
      remainingMeters != null && remainingMeters <= distanceThreshold;
  return nearByStops || nearByMeters;
}

class AlightingAlarmService {
  AlightingAlarmService() : _plugin = FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const int _ongoingNotificationId = 1001;
  static const int _alarmNotificationId = 1002;
  static const int _busApproachingNotificationId = 1003;
  static const int _busArrivedNotificationId = 1004;

  static final Int64List _strongAlarmVibration = Int64List.fromList(
    [0, 550, 220, 550, 220, 800],
  );
  static final Int64List _approachVibration = Int64List.fromList(
    [0, 350, 180, 350],
  );

  Future<void> ensureInitialized() async {
    if (_initialized || kIsWeb) return;
    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Abrir NoPonto',
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        linux: linuxSettings,
      );
      await _plugin.initialize(settings);
      _initialized = true;
    } catch (_) {}
  }

  Future<void> requestNotificationPermission() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    await ensureInitialized();
    if (!_initialized) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosImpl = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await iosImpl?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
    } catch (_) {}
  }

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

  Future<void> triggerAlightingAlarm({
    required String routeShortNumber,
    required String destinationName,
    required int? stopsRemaining,
    required double? remainingMeters,
  }) async {
    await NativeAndroidBridge.vibrateAlarm(
      pattern: const [0, 550, 220, 550, 220, 800],
    );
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
        'Hora de descer! (Linha $routeShortNumber)',
        detail,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'noponto_alighting_alarm_v2',
            'Alerta de Desembarque',
            channelDescription:
                'Alarme sonoro e vibratório ao se aproximar do seu ponto',
            importance: Importance.max,
            priority: Priority.max,
            fullScreenIntent: true,
            enableVibration: true,
            vibrationPattern: _strongAlarmVibration,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            playSound: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
          linux: const LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.critical,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> triggerBusApproachingNotification({
    required String routeShortNumber,
    required String stopName,
    required int? etaSeconds,
    required double? remainingMeters,
  }) async {
    await NativeAndroidBridge.vibrateAlarm(
      pattern: const [0, 350, 180, 350],
    );
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}

    if (kIsWeb) return;
    await ensureInitialized();
    if (!_initialized) return;

    final etaMin =
        etaSeconds != null ? (etaSeconds / 60).ceil().clamp(1, 99) : null;
    final distText =
        remainingMeters != null ? '${remainingMeters.round()}m' : '';
    final detail = etaMin != null
        ? 'Falta ~$etaMin min${distText.isNotEmpty ? ' ($distText)' : ''} até $stopName. Prepare-se na parada!'
        : 'O ônibus está se aproximando de $stopName. Prepare-se na parada!';

    try {
      await _plugin.show(
        _busApproachingNotificationId,
        'Ônibus se aproximando (Linha $routeShortNumber)',
        detail,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'noponto_boarding_alerts_v2',
            'Alertas de Embarque',
            channelDescription:
                'Avisos em tempo real quando o ônibus está chegando na sua parada',
            importance: Importance.high,
            priority: Priority.high,
            enableVibration: true,
            vibrationPattern: _approachVibration,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            playSound: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.active,
          ),
          linux: const LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.normal,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> triggerBusArrivedNotification({
    required String routeShortNumber,
    required String stopName,
    String? vehiclePrefix,
  }) async {
    await NativeAndroidBridge.vibrateAlarm(
      pattern: const [0, 550, 220, 550, 220, 800],
    );
    try {
      await HapticFeedback.heavyImpact();
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}

    if (kIsWeb) return;
    await ensureInitialized();
    if (!_initialized) return;

    final carLabel = vehiclePrefix != null && vehiclePrefix.isNotEmpty
        ? 'Carro $vehiclePrefix'
        : 'Seu ônibus';

    try {
      await _plugin.show(
        _busArrivedNotificationId,
        'Seu ônibus chegou! (Linha $routeShortNumber)',
        '$carLabel chegou em $stopName. Você já embarcou? Toque para começar o embarque.',
        NotificationDetails(
          android: AndroidNotificationDetails(
            'noponto_boarding_alerts_v2',
            'Alertas de Embarque',
            channelDescription:
                'Avisos em tempo real quando o ônibus está chegando na sua parada',
            importance: Importance.max,
            priority: Priority.max,
            fullScreenIntent: true,
            enableVibration: true,
            vibrationPattern: _strongAlarmVibration,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            playSound: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
          linux: const LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.critical,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> cancelBoardingNotifications() async {
    if (!_initialized || kIsWeb) return;
    try {
      await _plugin.cancel(_busApproachingNotificationId);
      await _plugin.cancel(_busArrivedNotificationId);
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
