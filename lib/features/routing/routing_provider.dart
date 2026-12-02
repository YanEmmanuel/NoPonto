import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/live_vehicle.dart';
import '../../data/models/planned_route.dart';
import '../../data/models/transit_stop.dart';
import '../../data/repositories/transit_repository.dart';
import '../map/providers/app_providers.dart';
import '../settings/app_preferences_provider.dart';
import '../trip/alighting_alarm_service.dart';
import '../trip/trip_controller.dart';
import 'approaching_bus_evaluator.dart';

enum MapPickTarget { origin, destination }

enum TransitLegPhase { waitingAtStop, onBoard }

class RoutingUiState {
  const RoutingUiState({
    this.origin,
    this.destination,
    this.departureTime,
    this.isLoading = false,
    this.errorMessage,
    this.plan,
    this.selectedItineraryIndex = 0,
    this.pickingTarget,
    this.isNavigating = false,
    this.activeLegIndex = 0,
    this.transitLegPhase = TransitLegPhase.waitingAtStop,
    this.approachingBus =
        const ApproachingBusSnapshot(stage: BusApproachStage.searching),
    this.boardedVehiclePrefix,
    this.ignoredVehiclePrefixes = const {},
    this.approachingNotifiedLegIndex,
    this.arrivedNotifiedLegIndex,
    this.alightingNotifiedLegIndex,
  });

  final PlaceSuggestion? origin;
  final PlaceSuggestion? destination;
  final DateTime? departureTime;
  final bool isLoading;
  final String? errorMessage;
  final RoutePlanResponse? plan;
  final int selectedItineraryIndex;
  final MapPickTarget? pickingTarget;
  final bool isNavigating;
  final int activeLegIndex;
  final TransitLegPhase transitLegPhase;
  final ApproachingBusSnapshot approachingBus;
  final String? boardedVehiclePrefix;
  final Set<String> ignoredVehiclePrefixes;
  final int? approachingNotifiedLegIndex;
  final int? arrivedNotifiedLegIndex;
  final int? alightingNotifiedLegIndex;

  bool get hasPlan => plan != null;

  PlannedItinerary? get selectedItinerary {
    final list = plan?.itineraries ?? const [];
    if (list.isEmpty) return null;
    final idx = selectedItineraryIndex.clamp(0, list.length - 1);
    return list[idx];
  }

  RouteLeg? get activeGuidedLeg {
    final it = selectedItinerary;
    if (it == null || it.legs.isEmpty) return null;
    final idx = activeLegIndex.clamp(0, it.legs.length - 1);
    return it.legs[idx];
  }

  bool get isWaitingAtStop =>
      isNavigating &&
      (activeGuidedLeg?.isTransit ?? false) &&
      transitLegPhase == TransitLegPhase.waitingAtStop;

  bool get isOnBoardGuidedBus =>
      isNavigating &&
      (activeGuidedLeg?.isTransit ?? false) &&
      transitLegPhase == TransitLegPhase.onBoard;

  RoutingUiState copyWith({
    PlaceSuggestion? origin,
    PlaceSuggestion? destination,
    bool clearDestination = false,
    DateTime? departureTime,
    bool clearDepartureTime = false,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    RoutePlanResponse? plan,
    bool clearPlan = false,
    int? selectedItineraryIndex,
    MapPickTarget? pickingTarget,
    bool clearPickingTarget = false,
    bool? isNavigating,
    int? activeLegIndex,
    TransitLegPhase? transitLegPhase,
    ApproachingBusSnapshot? approachingBus,
    String? boardedVehiclePrefix,
    bool clearBoardedVehiclePrefix = false,
    Set<String>? ignoredVehiclePrefixes,
    int? approachingNotifiedLegIndex,
    bool clearApproachingNotified = false,
    int? arrivedNotifiedLegIndex,
    bool clearArrivedNotified = false,
    int? alightingNotifiedLegIndex,
    bool clearAlightingNotified = false,
  }) {
    return RoutingUiState(
      origin: origin ?? this.origin,
      destination: clearDestination ? null : (destination ?? this.destination),
      departureTime:
          clearDepartureTime ? null : (departureTime ?? this.departureTime),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      plan: clearPlan ? null : (plan ?? this.plan),
      selectedItineraryIndex:
          selectedItineraryIndex ?? this.selectedItineraryIndex,
      pickingTarget:
          clearPickingTarget ? null : (pickingTarget ?? this.pickingTarget),
      isNavigating: isNavigating ?? this.isNavigating,
      activeLegIndex: activeLegIndex ?? this.activeLegIndex,
      transitLegPhase: transitLegPhase ?? this.transitLegPhase,
      approachingBus: approachingBus ?? this.approachingBus,
      boardedVehiclePrefix: clearBoardedVehiclePrefix
          ? null
          : (boardedVehiclePrefix ?? this.boardedVehiclePrefix),
      ignoredVehiclePrefixes:
          ignoredVehiclePrefixes ?? this.ignoredVehiclePrefixes,
      approachingNotifiedLegIndex: clearApproachingNotified
          ? null
          : (approachingNotifiedLegIndex ?? this.approachingNotifiedLegIndex),
      arrivedNotifiedLegIndex: clearArrivedNotified
          ? null
          : (arrivedNotifiedLegIndex ?? this.arrivedNotifiedLegIndex),
      alightingNotifiedLegIndex: clearAlightingNotified
          ? null
          : (alightingNotifiedLegIndex ?? this.alightingNotifiedLegIndex),
    );
  }
}

class RoutingController extends StateNotifier<RoutingUiState> {
  RoutingController(this._repo, this._alarmService, this._ref)
      : super(const RoutingUiState()) {
    _ref.listen<List<LiveVehicle>>(
      mapStateProvider.select((s) => s.liveVehicles),
      (_, nextVehicles) {
        if (state.isNavigating) {
          evaluateLiveVehicles(nextVehicles);
        }
      },
    );
  }

  final TransitRepository _repo;
  final AlightingAlarmService _alarmService;
  final Ref _ref;

  PlaceSuggestion _buildCurrentLocationOrigin() {
    final mapState = _ref.read(mapStateProvider);
    return PlaceSuggestion(
      id: 'gps:current',
      title: 'Minha localização atual',
      subtitle: 'João Pessoa - PB',
      lat: mapState.userLat,
      lng: mapState.userLng,
      source: 'gps',
    );
  }

  void ensureDefaultOrigin() {
    if (state.origin == null || state.origin!.source == 'gps') {
      state = state.copyWith(origin: _buildCurrentLocationOrigin());
    }
  }

  void resetOriginToCurrentLocation() {
    state = state.copyWith(
      origin: _buildCurrentLocationOrigin(),
      clearError: true,
    );
  }

  void setOrigin(PlaceSuggestion place) {
    state = state.copyWith(origin: place, clearError: true);
  }

  void setDestination(PlaceSuggestion place) {
    state = state.copyWith(destination: place, clearError: true);
  }

  void swapOriginAndDestination() {
    final orig = state.origin;
    final dest = state.destination;
    if (orig == null || dest == null) return;
    state = state.copyWith(
      origin: dest,
      destination: orig,
      clearError: true,
    );
  }

  Future<void> planRouteToStop(TransitStop stop) async {
    state = state.copyWith(
      origin: _buildCurrentLocationOrigin(),
      destination: PlaceSuggestion(
        id: 'stop:${stop.code}',
        title: stop.displayLabel,
        subtitle: stop.address,
        lat: stop.lat,
        lng: stop.lng,
        source: 'stop',
      ),
      clearError: true,
    );
    await calculatePlan();
  }

  void setDepartureTime(DateTime? time) {
    state = state.copyWith(
      departureTime: time,
      clearDepartureTime: time == null,
    );
  }

  void startMapPicking(MapPickTarget target) {
    ensureDefaultOrigin();
    state = state.copyWith(pickingTarget: target);
  }

  void cancelMapPicking() {
    state = state.copyWith(clearPickingTarget: true);
  }

  Future<void> confirmMapPick(double lat, double lng) async {
    final target = state.pickingTarget;
    if (target == null) return;
    final pinned = PlaceSuggestion(
      id: 'pin:${lat.toStringAsFixed(5)}_${lng.toStringAsFixed(5)}',
      title: target == MapPickTarget.origin
          ? 'Origem escolhida no mapa'
          : 'Destino escolhido no mapa',
      subtitle: '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
      lat: lat,
      lng: lng,
      source: 'pin',
    );
    if (target == MapPickTarget.origin) {
      state = state.copyWith(origin: pinned, clearPickingTarget: true);
    } else {
      state = state.copyWith(destination: pinned, clearPickingTarget: true);
    }

    if (state.origin != null && state.destination != null) {
      await calculatePlan();
    }
  }

  Future<void> calculatePlan() async {
    ensureDefaultOrigin();
    final orig = state.origin;
    final dest = state.destination;
    if (orig == null || dest == null) return;

    state = state.copyWith(
      isLoading: true,
      clearError: true,
      isNavigating: false,
      activeLegIndex: 0,
      transitLegPhase: TransitLegPhase.waitingAtStop,
      approachingBus:
          const ApproachingBusSnapshot(stage: BusApproachStage.searching),
      clearBoardedVehiclePrefix: true,
      ignoredVehiclePrefixes: const {},
      clearApproachingNotified: true,
      clearArrivedNotified: true,
      clearAlightingNotified: true,
    );

    try {
      final response = await _repo.planMultimodalRoute(
        originLat: orig.lat,
        originLng: orig.lng,
        destLat: dest.lat,
        destLng: dest.lng,
        departureTime: state.departureTime,
        originLabel: orig.title,
        destLabel: dest.title,
      );

      state = state.copyWith(
        isLoading: false,
        plan: response,
        selectedItineraryIndex: 0,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage:
            'Não foi possível calcular a rota agora. Verifique a conexão com a API NoPonto.',
      );
    }
  }

  void selectItinerary(int index) {
    state = state.copyWith(
      selectedItineraryIndex: index,
      isNavigating: false,
      activeLegIndex: 0,
      transitLegPhase: TransitLegPhase.waitingAtStop,
      approachingBus:
          const ApproachingBusSnapshot(stage: BusApproachStage.searching),
      clearBoardedVehiclePrefix: true,
      ignoredVehiclePrefixes: const {},
      clearApproachingNotified: true,
      clearArrivedNotified: true,
      clearAlightingNotified: true,
    );
  }

  void startGuidedNavigation() {
    if (state.selectedItinerary == null) return;
    state = state.copyWith(
      isNavigating: true,
      activeLegIndex: 0,
      transitLegPhase: TransitLegPhase.waitingAtStop,
      approachingBus:
          const ApproachingBusSnapshot(stage: BusApproachStage.searching),
      clearBoardedVehiclePrefix: true,
      ignoredVehiclePrefixes: const {},
      clearApproachingNotified: true,
      clearArrivedNotified: true,
      clearAlightingNotified: true,
    );

    final firstTransit = state.selectedItinerary!.transitLegs.firstOrNull;
    if (firstTransit?.routeCode != null) {
      _ref
          .read(mapStateProvider.notifier)
          .selectRoute(firstTransit!.routeCode!);
    }
    evaluateLiveVehicles(_ref.read(mapStateProvider).liveVehicles);
  }

  void nextGuidedStep() {
    final it = state.selectedItinerary;
    if (it == null) return;
    final nextIdx = state.activeLegIndex + 1;
    if (nextIdx >= it.legs.length) {
      stopGuidedNavigation();
      return;
    }
    state = state.copyWith(
      activeLegIndex: nextIdx,
      transitLegPhase: TransitLegPhase.waitingAtStop,
      approachingBus:
          const ApproachingBusSnapshot(stage: BusApproachStage.searching),
      clearBoardedVehiclePrefix: true,
      ignoredVehiclePrefixes: const {},
      clearApproachingNotified: true,
      clearArrivedNotified: true,
      clearAlightingNotified: true,
    );
    final leg = it.legs[nextIdx];
    if (leg.isTransit && leg.routeCode != null) {
      _ref.read(mapStateProvider.notifier).selectRoute(leg.routeCode!);
    }
    evaluateLiveVehicles(_ref.read(mapStateProvider).liveVehicles);
  }

  void prevGuidedStep() {
    if (state.isOnBoardGuidedBus) {
      returnToWaitingAtStop();
      return;
    }
    if (state.activeLegIndex <= 0) return;
    final prevIdx = state.activeLegIndex - 1;
    state = state.copyWith(
      activeLegIndex: prevIdx,
      transitLegPhase: TransitLegPhase.waitingAtStop,
      approachingBus:
          const ApproachingBusSnapshot(stage: BusApproachStage.searching),
      clearBoardedVehiclePrefix: true,
      ignoredVehiclePrefixes: const {},
      clearApproachingNotified: true,
      clearArrivedNotified: true,
      clearAlightingNotified: true,
    );
    evaluateLiveVehicles(_ref.read(mapStateProvider).liveVehicles);
  }

  void confirmBoarding({String? vehiclePrefix}) {
    final leg = state.activeGuidedLeg;
    if (!state.isNavigating || leg == null || !leg.isTransit) return;

    final resolvedPrefix = vehiclePrefix ??
        state.approachingBus.vehicle?.vehiclePrefix ??
        leg.vehiclePrefix;

    state = state.copyWith(
      transitLegPhase: TransitLegPhase.onBoard,
      boardedVehiclePrefix: resolvedPrefix,
    );
    _alarmService.cancelBoardingNotifications();
  }

  void returnToWaitingAtStop() {
    if (!state.isNavigating) return;
    state = state.copyWith(
      transitLegPhase: TransitLegPhase.waitingAtStop,
      clearBoardedVehiclePrefix: true,
    );
    evaluateLiveVehicles(_ref.read(mapStateProvider).liveVehicles);
  }

  void skipCurrentVehicle() {
    final currentPrefix = state.approachingBus.vehicle?.vehiclePrefix;
    if (currentPrefix == null) return;

    final updatedIgnored = {...state.ignoredVehiclePrefixes, currentPrefix};
    state = state.copyWith(
      ignoredVehiclePrefixes: updatedIgnored,
      clearApproachingNotified: true,
      clearArrivedNotified: true,
    );
    _alarmService.cancelBoardingNotifications();
    evaluateLiveVehicles(_ref.read(mapStateProvider).liveVehicles);
  }

  void evaluateLiveVehicles(List<LiveVehicle> vehicles) {
    final leg = state.activeGuidedLeg;
    if (!state.isNavigating || leg == null || !leg.isTransit) return;

    final matchingRouteVehicles = leg.routeCode != null
        ? vehicles.where((v) => v.routeCode == leg.routeCode).toList()
        : vehicles;
    final pool =
        matchingRouteVehicles.isNotEmpty ? matchingRouteVehicles : vehicles;

    if (state.transitLegPhase == TransitLegPhase.waitingAtStop) {
      final snapshot = ApproachingBusEvaluator.evaluate(
        leg: leg,
        liveVehicles: pool,
        ignoredVehiclePrefixes: state.ignoredVehiclePrefixes,
      );

      final legIdx = state.activeLegIndex;
      var approachingNotified = state.approachingNotifiedLegIndex;
      var arrivedNotified = state.arrivedNotifiedLegIndex;

      if (snapshot.stage == BusApproachStage.arrived &&
          arrivedNotified != legIdx) {
        arrivedNotified = legIdx;
        approachingNotified = legIdx;
        _alarmService.triggerBusArrivedNotification(
          routeShortNumber: leg.shortNumber ?? '',
          stopName: leg.boardStop?.displayLabel ?? 'sua parada',
          vehiclePrefix: snapshot.vehicle?.vehiclePrefix,
        );
      } else if (snapshot.stage == BusApproachStage.approaching &&
          approachingNotified != legIdx) {
        approachingNotified = legIdx;
        _alarmService.triggerBusApproachingNotification(
          routeShortNumber: leg.shortNumber ?? '',
          stopName: leg.boardStop?.displayLabel ?? 'sua parada',
          etaSeconds: snapshot.etaSeconds,
          remainingMeters: snapshot.remainingMeters,
        );
      }

      state = state.copyWith(
        approachingBus: snapshot,
        approachingNotifiedLegIndex: approachingNotified,
        arrivedNotifiedLegIndex: arrivedNotified,
      );
      return;
    }

    if (state.transitLegPhase == TransitLegPhase.onBoard &&
        leg.alightStop != null &&
        pool.isNotEmpty) {
      final targetPrefix = state.boardedVehiclePrefix ?? leg.vehiclePrefix;
      final bus = pool.firstWhere(
        (v) => targetPrefix != null && v.vehiclePrefix == targetPrefix,
        orElse: () => pool.first,
      );
      final remMeters =
          math.max(0.0, leg.alightStop!.distanceMeters - bus.distMeters);
      final stopsRemaining = (remMeters / 350.0).ceil();
      final stopThreshold =
          _ref.read(appPreferencesProvider).alightingAlarmStops;

      final shouldTrigger = shouldTriggerAlightingAlarm(
        stopsRemaining: stopsRemaining,
        remainingMeters: remMeters,
        alreadyTriggered: state.alightingNotifiedLegIndex == state.activeLegIndex,
        stopThreshold: stopThreshold,
      );

      if (shouldTrigger) {
        state = state.copyWith(
          alightingNotifiedLegIndex: state.activeLegIndex,
        );
        _alarmService.triggerAlightingAlarm(
          routeShortNumber: leg.shortNumber ?? '',
          destinationName: leg.alightStop!.displayLabel,
          stopsRemaining: stopsRemaining,
          remainingMeters: remMeters,
        );
      }
    }
  }

  void stopGuidedNavigation() {
    _alarmService.cancelBoardingNotifications();
    state = state.copyWith(
      isNavigating: false,
      activeLegIndex: 0,
      transitLegPhase: TransitLegPhase.waitingAtStop,
      approachingBus:
          const ApproachingBusSnapshot(stage: BusApproachStage.searching),
      clearBoardedVehiclePrefix: true,
      ignoredVehiclePrefixes: const {},
      clearApproachingNotified: true,
      clearArrivedNotified: true,
      clearAlightingNotified: true,
    );
  }

  void clearRouting() {
    _alarmService.cancelBoardingNotifications();
    state = const RoutingUiState();
  }
}

final routingProvider =
    StateNotifierProvider<RoutingController, RoutingUiState>((ref) {
  return RoutingController(
    ref.watch(transitRepositoryProvider),
    ref.watch(alightingAlarmServiceProvider),
    ref,
  );
});
