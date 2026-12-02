import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/live_vehicle.dart';
import '../../data/models/transit_route.dart';
import '../../data/repositories/transit_repository.dart';
import '../map/providers/app_providers.dart';
import 'alighting_alarm_service.dart';
import 'trip_state.dart';

class TripController extends StateNotifier<ActiveTripState?> {
  TripController(this._repo, this._alarmService) : super(null) {
    _vehiclesSub = _repo.liveVehiclesStream.listen(_onVehiclesUpdate);
    _restoreSavedTrip();
  }

  static const _crowdOptInPrefKey = 'noponto_crowdsource_opt_in';

  final TransitRepository _repo;
  final AlightingAlarmService _alarmService;
  StreamSubscription<VehiclesUpdateEvent>? _vehiclesSub;
  Timer? _crowdsourceTimer;
  Timer? _notificationRefreshTimer;
  List<OrderedRouteStop> _routeStops = const [];
  String _ephemeralSessionId = _generateSessionId();

  static String _generateSessionId() {
    final rng = math.Random();
    final hex = List.generate(12, (_) => rng.nextInt(16).toRadixString(16)).join();
    return 'trip_$hex';
  }

  Future<void> _restoreSavedTrip() async {
    try {
      final saved = await _repo.loadActiveTrip();
      if (saved == null) return;

      final cityCfg = await _repo.fetchCityConfig();
      final crowdOptIn = await _loadCrowdOptIn();
      final restored = ActiveTripState.fromSqliteRow(
        saved,
        integrationCardName: cityCfg.integrationCardName,
        crowdsourceEnabled: crowdOptIn,
      );

      // Se a janela de integração já expirou há mais de 30 min, limpa a viagem antiga
      final expiresAt = restored.boardedAt.add(
        Duration(minutes: restored.integrationMinutes + 30),
      );
      if (DateTime.now().isAfter(expiresAt)) {
        await _repo.clearActiveTrip();
        return;
      }

      state = restored;
      final details = await _repo.getRouteDetails(restored.routeCode);
      if (details != null) {
        _routeStops = details.stops;
      }
      _repo.subscribeRouteRealtime(restored.routeCode);
      _startBackgroundTimers();
    } catch (_) {
      // Ambiente de teste ou DB ainda não inicializado
    }
  }

  Future<bool> _loadCrowdOptIn() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_crowdOptInPrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setCrowdsourceEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_crowdOptInPrefKey, enabled);
    } catch (_) {}

    if (state != null) {
      state = state!.copyWith(crowdsourceEnabled: enabled);
      if (enabled) {
        _startCrowdsourceTimer();
      } else {
        _crowdsourceTimer?.cancel();
        _crowdsourceTimer = null;
      }
    }
  }

  /// Inicia o Modo Viagem (Copiloto de Embarque) + Cronômetro de Integração Temporal.
  Future<void> startTrip({
    required TransitRouteDetails routeDetails,
    required LiveVehicle vehicle,
    required OrderedRouteStop destinationStop,
    int? overrideIntegrationMinutes,
    String? overrideCardName,
  }) async {
    final cityCfg = overrideIntegrationMinutes == null
        ? await _repo.fetchCityConfig()
        : null;
    final integrationMinutes =
        overrideIntegrationMinutes ?? cityCfg?.integrationMinutes ?? 120;
    final cardName = overrideCardName ?? cityCfg?.integrationCardName ?? 'Passe Legal';
    final crowdOptIn = await _loadCrowdOptIn();

    _ephemeralSessionId = _generateSessionId();
    _routeStops = routeDetails.stops;

    final stopsAhead = _countStopsBetween(
      vehicle.distMeters,
      destinationStop.distanceMeters,
    );
    final remMeters =
        math.max(0.0, destinationStop.distanceMeters - vehicle.distMeters);
    final eta = vehicle.nextStopEtas
        .where((e) => e.stopCode == destinationStop.code)
        .map((e) => e.etaSeconds)
        .firstOrNull;

    final trip = ActiveTripState(
      routeCode: routeDetails.summary.code,
      routeShortNumber: routeDetails.summary.shortNumber,
      routeName: routeDetails.summary.name,
      vehiclePrefix: vehicle.vehiclePrefix,
      destinationStopCode: destinationStop.code,
      destinationStopName: destinationStop.displayLabel,
      destinationDistanceMeters: destinationStop.distanceMeters,
      startDistanceMeters: vehicle.distMeters,
      currentDistanceMeters: vehicle.distMeters,
      stopsRemaining: stopsAhead,
      remainingMeters: remMeters,
      etaSeconds: eta,
      boardedAt: DateTime.now(),
      integrationMinutes: integrationMinutes,
      integrationCardName: cardName,
      crowdsourceEnabled: crowdOptIn,
      occupancy: vehicle.occupancy,
      acStatus: vehicle.acStatus,
      incident: vehicle.incident,
    );

    state = trip;
    await _repo.saveActiveTrip(trip.toSqliteRow());
    _repo.subscribeRouteRealtime(trip.routeCode);
    _startBackgroundTimers();

    await _evaluateAlarmAndNotifications(trip);
  }

  void _onVehiclesUpdate(VehiclesUpdateEvent event) {
    final current = state;
    if (current == null || event.routeCode != current.routeCode) return;

    final match = event.vehicles
        .where((v) => v.vehiclePrefix == current.vehiclePrefix)
        .firstOrNull;
    if (match == null) return;

    applyVehicleTelemetry(match);
  }

  /// Método público (também usado em testes unitários) para atualizar o progresso da viagem.
  Future<void> applyVehicleTelemetry(LiveVehicle vehicle) async {
    final current = state;
    if (current == null) return;

    final remainingMeters =
        current.destinationDistanceMeters - vehicle.distMeters;
    final passedDestination = remainingMeters <= -40;
    final stopsRemaining = passedDestination
        ? 0
        : _countStopsBetween(
            vehicle.distMeters,
            current.destinationDistanceMeters,
          );
    final eta = vehicle.nextStopEtas
        .where((e) => e.stopCode == current.destinationStopCode)
        .map((e) => e.etaSeconds)
        .firstOrNull;

    final shouldTrigger = shouldTriggerAlightingAlarm(
      stopsRemaining: stopsRemaining,
      remainingMeters: remainingMeters.clamp(0.0, 999999.0),
      alreadyTriggered: current.alarmTriggered,
    );

    final updated = current.copyWith(
      currentDistanceMeters: vehicle.distMeters,
      stopsRemaining: stopsRemaining,
      remainingMeters: math.max(0.0, remainingMeters),
      etaSeconds: eta ?? (passedDestination ? 0 : current.etaSeconds),
      alarmTriggered: current.alarmTriggered || shouldTrigger,
      isCompleted: passedDestination,
      occupancy: vehicle.occupancy,
      acStatus: vehicle.acStatus,
      incident: vehicle.incident,
    );

    state = updated;

    if (shouldTrigger) {
      await _repo.saveActiveTrip(updated.toSqliteRow());
      await _alarmService.triggerAlightingAlarm(
        routeShortNumber: updated.routeShortNumber,
        destinationName: updated.destinationStopName,
        stopsRemaining: updated.stopsRemaining,
        remainingMeters: updated.remainingMeters,
      );
    }
  }

  Future<void> _evaluateAlarmAndNotifications(ActiveTripState trip) async {
    final shouldTrigger = shouldTriggerAlightingAlarm(
      stopsRemaining: trip.stopsRemaining,
      remainingMeters: trip.remainingMeters,
      alreadyTriggered: trip.alarmTriggered,
    );
    if (shouldTrigger) {
      final updated = trip.copyWith(alarmTriggered: true);
      state = updated;
      await _repo.saveActiveTrip(updated.toSqliteRow());
      await _alarmService.triggerAlightingAlarm(
        routeShortNumber: updated.routeShortNumber,
        destinationName: updated.destinationStopName,
        stopsRemaining: updated.stopsRemaining,
        remainingMeters: updated.remainingMeters,
      );
    }

    await _alarmService.showOngoingTripNotification(
      routeShortNumber: trip.routeShortNumber,
      destinationName: trip.destinationStopName,
      stopsRemaining: trip.stopsRemaining,
      remainingIntegration: trip.remainingIntegration(DateTime.now()),
    );
  }

  void dismissAlarm() {
    if (state == null) return;
    state = state!.copyWith(alarmDismissed: true);
  }

  Future<void> endTrip() async {
    _crowdsourceTimer?.cancel();
    _crowdsourceTimer = null;
    _notificationRefreshTimer?.cancel();
    _notificationRefreshTimer = null;
    state = null;
    await _repo.clearActiveTrip();
    await _alarmService.cancelAllTripNotifications();
  }

  void _startBackgroundTimers() {
    _notificationRefreshTimer?.cancel();
    _notificationRefreshTimer =
        Timer.periodic(const Duration(seconds: 30), (_) {
      final trip = state;
      if (trip == null) return;
      _alarmService.showOngoingTripNotification(
        routeShortNumber: trip.routeShortNumber,
        destinationName: trip.destinationStopName,
        stopsRemaining: trip.stopsRemaining,
        remainingIntegration: trip.remainingIntegration(DateTime.now()),
      );
    });

    if (state?.crowdsourceEnabled == true) {
      _startCrowdsourceTimer();
    }
  }

  void _startCrowdsourceTimer() {
    _crowdsourceTimer?.cancel();
    // Crowdsourcing passivo de GPS ativo apenas no Android/iOS (evita erro no Linux desktop)
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }

    _crowdsourceTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
      final trip = state;
      if (trip == null || !trip.crowdsourceEnabled) return;
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 5),
          ),
        );
        _repo.sendCrowdsourcePing(
          ephemeralSessionId: _ephemeralSessionId,
          routeCode: trip.routeCode,
          vehiclePrefix: trip.vehiclePrefix,
          lat: pos.latitude,
          lng: pos.longitude,
          speedKmh: math.max(0.0, pos.speed * 3.6),
          accuracyMeters: pos.accuracy,
        );
      } catch (_) {}
    });
  }

  int _countStopsBetween(double fromMeters, double toMeters) {
    if (_routeStops.isEmpty) {
      final rem = math.max(0.0, toMeters - fromMeters);
      return (rem / 350).ceil();
    }
    return _routeStops
        .where(
          (s) => s.distanceMeters > fromMeters && s.distanceMeters <= toMeters,
        )
        .length;
  }

  @override
  void dispose() {
    _vehiclesSub?.cancel();
    _crowdsourceTimer?.cancel();
    _notificationRefreshTimer?.cancel();
    super.dispose();
  }
}

final alightingAlarmServiceProvider = Provider<AlightingAlarmService>((ref) {
  return AlightingAlarmService();
});

final tripControllerProvider =
    StateNotifierProvider<TripController, ActiveTripState?>((ref) {
  return TripController(
    ref.watch(transitRepositoryProvider),
    ref.watch(alightingAlarmServiceProvider),
  );
});
