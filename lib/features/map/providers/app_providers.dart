import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../data/local/local_sqlite_database.dart';
import '../../../data/models/city_config.dart';
import '../../../data/models/fleet_status.dart';
import '../../../data/models/live_vehicle.dart';
import '../../../data/models/transit_route.dart';
import '../../../data/models/transit_stop.dart';
import '../../../data/remote/noponto_api_client.dart';
import '../../../data/remote/noponto_socket_client.dart';
import '../../../data/repositories/transit_repository.dart';
import '../../widget/home_widget_updater.dart';

// -----------------------------------------------------------------------------
// Core Data Providers
// -----------------------------------------------------------------------------

final localDbProvider = Provider<LocalSqliteDatabase>((ref) {
  return LocalSqliteDatabase();
});

final apiClientProvider = Provider<NoPontoApiClient>((ref) {
  return NoPontoApiClient();
});

final socketClientProvider = Provider<NoPontoSocketClient>((ref) {
  final client = NoPontoSocketClient();
  ref.onDispose(client.dispose);
  return client;
});

final transitRepositoryProvider = Provider<TransitRepository>((ref) {
  return TransitRepository(
    localDb: ref.watch(localDbProvider),
    apiClient: ref.watch(apiClientProvider),
    socketClient: ref.watch(socketClientProvider),
  );
});

/// Sessão efêmera anônima (sem conta/login) usada para presença na parada e rate limit de reportes.
final anonymousSessionIdProvider = Provider<String>((ref) {
  final rng = math.Random();
  return List.generate(16, (_) => rng.nextInt(16).toRadixString(16)).join();
});

final cityConfigProvider = FutureProvider<CityConfig>((ref) {
  return ref.watch(transitRepositoryProvider).fetchCityConfig('jpa');
});

final punctualityProvider =
    FutureProvider.family<PunctualityStats?, String>((ref, routeCode) {
  return ref.watch(transitRepositoryProvider).fetchPunctuality(routeCode);
});

// -----------------------------------------------------------------------------
// Theme (OLED Pure Dark #000000 default) & 1s Clock for Live Counters
// -----------------------------------------------------------------------------

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.dark);

final liveClockProvider = StreamProvider<DateTime>((ref) {
  return Stream<DateTime>.periodic(
    const Duration(seconds: 1),
    (_) => DateTime.now(),
  );
});

// -----------------------------------------------------------------------------
// Initial Static Bundle Sync (Background, Non-Blocking)
// -----------------------------------------------------------------------------

final initialSyncProvider = FutureProvider<SyncResult>((ref) async {
  try {
    final repo = ref.watch(transitRepositoryProvider);
    final result = await repo.syncStaticBundle();
    final notifier = ref.read(mapStateProvider.notifier);
    if (ref.read(mapStateProvider).viewportStops.isEmpty) {
      await notifier.refreshViewportStops(
        minLat: -7.18,
        maxLat: -7.08,
        minLng: -34.92,
        maxLng: -34.82,
      );
    }
    await notifier.refreshNearbyStops();
    return result;
  } catch (_) {
    return const SyncResult(updated: false, offlineFallback: true);
  }
});

// -----------------------------------------------------------------------------
// Main Map & Bottom Sheet State
// -----------------------------------------------------------------------------

class MapUiState {
  const MapUiState({
    this.userLat = AppConfig.defaultLat,
    this.userLng = AppConfig.defaultLng,
    this.nearbyStops = const [],
    this.viewportStops = const [],
    this.selectedStop,
    this.selectedRoute,
    this.fleetStatus,
    this.liveVehicles = const [],
    this.pollingIntervalMs = 10000,
    this.isLoadingRoute = false,
    this.isOffline = false,
    this.directionFilter = 'all',
  });

  final double userLat;
  final double userLng;
  final List<TransitStop> nearbyStops;

  /// Todas as paradas visíveis na viewport atual (vindas do SQLite offline para clustering).
  final List<TransitStop> viewportStops;
  final TransitStop? selectedStop;
  final TransitRouteDetails? selectedRoute;
  final FleetOperatingStatus? fleetStatus;
  final List<LiveVehicle> liveVehicles;
  final int pollingIntervalMs;
  final bool isLoadingRoute;
  final bool isOffline;
  final String directionFilter; // 'all' | 'outbound' | 'inbound'

  TransitStop? get activeStop =>
      selectedStop ?? (nearbyStops.isNotEmpty ? nearbyStops.first : null);

  List<TransitStop> get mapStops =>
      viewportStops.isNotEmpty ? viewportStops : nearbyStops;

  MapUiState copyWith({
    double? userLat,
    double? userLng,
    List<TransitStop>? nearbyStops,
    List<TransitStop>? viewportStops,
    TransitStop? selectedStop,
    bool clearSelectedStop = false,
    TransitRouteDetails? selectedRoute,
    bool clearSelectedRoute = false,
    FleetOperatingStatus? fleetStatus,
    bool clearFleetStatus = false,
    List<LiveVehicle>? liveVehicles,
    int? pollingIntervalMs,
    bool? isLoadingRoute,
    bool? isOffline,
    String? directionFilter,
  }) {
    return MapUiState(
      userLat: userLat ?? this.userLat,
      userLng: userLng ?? this.userLng,
      nearbyStops: nearbyStops ?? this.nearbyStops,
      viewportStops: viewportStops ?? this.viewportStops,
      selectedStop:
          clearSelectedStop ? null : (selectedStop ?? this.selectedStop),
      selectedRoute:
          clearSelectedRoute ? null : (selectedRoute ?? this.selectedRoute),
      fleetStatus:
          clearFleetStatus ? null : (fleetStatus ?? this.fleetStatus),
      liveVehicles: liveVehicles ?? this.liveVehicles,
      pollingIntervalMs: pollingIntervalMs ?? this.pollingIntervalMs,
      isLoadingRoute: isLoadingRoute ?? this.isLoadingRoute,
      isOffline: isOffline ?? this.isOffline,
      directionFilter: directionFilter ?? this.directionFilter,
    );
  }
}

class MapStateNotifier extends StateNotifier<MapUiState> {
  MapStateNotifier(this._repo, this._sessionId) : super(const MapUiState()) {
    _vehiclesSub = _repo.liveVehiclesStream.listen((event) {
      if (state.selectedRoute?.summary.code == event.routeCode) {
        state = state.copyWith(
          liveVehicles: event.vehicles,
          fleetStatus: event.fleetStatus ?? state.fleetStatus,
          pollingIntervalMs: event.pollingIntervalMs,
          isOffline: false,
        );
      }
    });

    _presenceSub = _repo.stopPresenceStream.listen((event) {
      final active = state.activeStop;
      if (active != null && active.code == event.stopCode) {
        state = state.copyWith(
          selectedStop: active.copyWith(waitingCount: event.waitingCount),
        );
      }
    });

    _connectionSub = _repo.socketConnectionStream.listen((connected) {
      state = state.copyWith(isOffline: !connected);
    });
  }

  final TransitRepository _repo;
  final String _sessionId;
  StreamSubscription<VehiclesUpdateEvent>? _vehiclesSub;
  StreamSubscription<StopPresenceEvent>? _presenceSub;
  StreamSubscription<bool>? _connectionSub;

  Future<void> updateUserLocation(double lat, double lng) async {
    state = state.copyWith(userLat: lat, userLng: lng);
    await refreshNearbyStops();
  }

  Future<void> refreshViewportStops({
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
  }) async {
    try {
      final stops = await _repo.getStopsInViewportOffline(
        minLat: minLat,
        maxLat: maxLat,
        minLng: minLng,
        maxLng: maxLng,
      );
      if (mounted && stops.isNotEmpty) {
        state = state.copyWith(viewportStops: stops);
      }
    } catch (_) {
      // Ignora erro transitório de leitura offline
    }
  }

  Future<void> refreshNearbyStops() async {
    try {
      final offlineStops = await _repo.getNearbyStopsOffline(
        lat: state.userLat,
        lng: state.userLng,
      );
      if (mounted && offlineStops.isNotEmpty) {
        state = state.copyWith(
          nearbyStops: offlineStops,
          selectedStop: state.selectedStop ?? offlineStops.first,
        );
      }
    } catch (_) {}

    try {
      final onlineStops = await _repo.fetchNearbyStopsOnline(
        lat: state.userLat,
        lng: state.userLng,
      );
      if (mounted && onlineStops.isNotEmpty) {
        final keptSelected = state.selectedStop != null
            ? onlineStops.firstWhere(
                (s) => s.code == state.selectedStop!.code,
                orElse: () => onlineStops.first,
              )
            : onlineStops.first;
        state = state.copyWith(
          nearbyStops: onlineStops,
          selectedStop: keptSelected,
        );
        await HomeWidgetUpdater.syncFavoriteStopToWidget(keptSelected);

        // Carrega horários oficiais e status da frota da parada mais próxima automaticamente
        final detailed = await _repo.getStopDetails(keptSelected.code);
        if (mounted &&
            detailed != null &&
            state.selectedStop?.code == keptSelected.code) {
          final enriched = detailed.copyWith(
            walkingDistanceMeters: keptSelected.walkingDistanceMeters,
          );
          state = state.copyWith(selectedStop: enriched);
          await HomeWidgetUpdater.syncFavoriteStopToWidget(enriched);
        }
      }
    } catch (_) {}
  }

  Future<void> selectStop(TransitStop stop) async {
    state = state.copyWith(selectedStop: stop);
    _repo.joinStopPresence(stop.code, _sessionId);

    // Enriquecimento com /v1/stops/:code (todas as linhas, ETAs, horários e presença)
    final detailed = await _repo.getStopDetails(stop.code);
    if (detailed != null && state.selectedStop?.code == stop.code) {
      final merged = detailed.copyWith(
        walkingDistanceMeters: stop.walkingDistanceMeters,
      );
      state = state.copyWith(selectedStop: merged);
      await HomeWidgetUpdater.syncFavoriteStopToWidget(merged);
    }
  }

  Future<TransitStop?> selectStopByCode(String stopCode) async {
    final detailed = await _repo.getStopDetails(stopCode);
    if (detailed == null) return null;
    state = state.copyWith(selectedStop: detailed, clearSelectedRoute: true);
    _repo.unsubscribeRouteRealtime();
    _repo.joinStopPresence(detailed.code, _sessionId);
    await HomeWidgetUpdater.syncFavoriteStopToWidget(detailed);
    return detailed;
  }

  Future<void> selectRoute(String routeCode) async {
    state = state.copyWith(isLoadingRoute: true, directionFilter: 'all');
    final details = await _repo.getRouteDetails(routeCode);
    if (details == null) {
      state = state.copyWith(isLoadingRoute: false);
      return;
    }

    state = state.copyWith(
      selectedRoute: details,
      fleetStatus: details.fleetStatus,
      clearFleetStatus: details.fleetStatus == null,
      liveVehicles: details.initialLiveVehicles,
      isLoadingRoute: false,
    );

    _repo.subscribeRouteRealtime(details.summary.code);
  }

  void clearSelectedRoute() {
    _repo.unsubscribeRouteRealtime();
    state = state.copyWith(
      clearSelectedRoute: true,
      clearFleetStatus: true,
      liveVehicles: const [],
      directionFilter: 'all',
    );
  }

  void setDirectionFilter(String filter) {
    state = state.copyWith(directionFilter: filter);
  }

  @override
  void dispose() {
    _vehiclesSub?.cancel();
    _presenceSub?.cancel();
    _connectionSub?.cancel();
    _repo.unsubscribeRouteRealtime();
    _repo.leaveStopPresence();
    super.dispose();
  }
}

final mapStateProvider =
    StateNotifierProvider<MapStateNotifier, MapUiState>((ref) {
  return MapStateNotifier(
    ref.watch(transitRepositoryProvider),
    ref.watch(anonymousSessionIdProvider),
  );
});
