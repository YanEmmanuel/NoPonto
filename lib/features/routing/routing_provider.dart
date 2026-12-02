import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/planned_route.dart';
import '../../data/models/transit_stop.dart';
import '../../data/repositories/transit_repository.dart';
import '../map/providers/app_providers.dart';

enum MapPickTarget { origin, destination }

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
    );
  }
}

class RoutingController extends StateNotifier<RoutingUiState> {
  RoutingController(this._repo, this._ref) : super(const RoutingUiState());

  final TransitRepository _repo;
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
    if (state.origin != null) return;
    state = state.copyWith(origin: _buildCurrentLocationOrigin());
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
    );
  }

  void startGuidedNavigation() {
    if (state.selectedItinerary == null) return;
    state = state.copyWith(isNavigating: true, activeLegIndex: 0);
    final firstTransit = state.selectedItinerary!.transitLegs.firstOrNull;
    if (firstTransit?.routeCode != null) {
      _ref
          .read(mapStateProvider.notifier)
          .selectRoute(firstTransit!.routeCode!);
    }
  }

  void nextGuidedStep() {
    final it = state.selectedItinerary;
    if (it == null) return;
    final nextIdx = state.activeLegIndex + 1;
    if (nextIdx >= it.legs.length) {
      stopGuidedNavigation();
      return;
    }
    state = state.copyWith(activeLegIndex: nextIdx);
    final leg = it.legs[nextIdx];
    if (leg.isTransit && leg.routeCode != null) {
      _ref.read(mapStateProvider.notifier).selectRoute(leg.routeCode!);
    }
  }

  void prevGuidedStep() {
    if (state.activeLegIndex <= 0) return;
    state = state.copyWith(activeLegIndex: state.activeLegIndex - 1);
  }

  void stopGuidedNavigation() {
    state = state.copyWith(isNavigating: false, activeLegIndex: 0);
  }

  void clearRouting() {
    state = const RoutingUiState();
  }
}

final routingProvider =
    StateNotifierProvider<RoutingController, RoutingUiState>((ref) {
  return RoutingController(ref.watch(transitRepositoryProvider), ref);
});
