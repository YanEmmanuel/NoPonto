import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../local/local_sqlite_database.dart';
import '../models/sync_bundle.dart';
import '../models/city_config.dart';
import '../models/favorite_item.dart';
import '../models/live_vehicle.dart';
import '../models/planned_route.dart';
import '../models/transit_route.dart';
import '../models/transit_stop.dart';
import '../remote/noponto_api_client.dart';
import '../remote/noponto_socket_client.dart';

class SyncResult {
  const SyncResult({
    required this.updated,
    required this.offlineFallback,
    this.version,
  });

  final bool updated;
  final bool offlineFallback;
  final String? version;
}

/// Camada de repositório Offline-First (exclusivamente contra nossa API NestJS + SQLite local).
class TransitRepository {
  TransitRepository({
    required this.localDb,
    required this.apiClient,
    required this.socketClient,
  });

  final LocalSqliteDatabase localDb;
  final NoPontoApiClient apiClient;
  final NoPontoSocketClient socketClient;

  /// Na primeira abertura, carrega o pacote de paradas/linhas embutido no app
  /// para que mapa e busca funcionem na hora, mesmo sem internet ou com a API fora.
  Future<void> _seedFromAssetIfEmpty() async {
    try {
      if (await localDb.getSyncedVersion() != null) return;
      final raw = await rootBundle.loadString('assets/seed/bundle.json');
      final json = await compute(_decodeJsonMap, raw);
      await localDb.saveBundle(SyncBundle.fromJson(json));
    } catch (e) {
      debugPrint('NoPonto seed falhou: $e');
    }
  }

  Future<SyncResult> syncStaticBundle() async {
    await _seedFromAssetIfEmpty();
    final currentVersion = await localDb.getSyncedVersion();
    try {
      final bundle = await apiClient.fetchStaticBundle(
        currentVersion: currentVersion,
      );
      if (bundle == null) {
        return SyncResult(
          updated: false,
          offlineFallback: false,
          version: currentVersion,
        );
      }

      await localDb.saveBundle(bundle);
      return SyncResult(
        updated: true,
        offlineFallback: false,
        version: bundle.version,
      );
    } catch (_) {
      return SyncResult(
        updated: false,
        offlineFallback: true,
        version: currentVersion,
      );
    }
  }

  Future<List<TransitStop>> getStopsInViewportOffline({
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
  }) {
    return localDb.queryStopsInBounds(
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
    );
  }

  Future<List<TransitStop>> getNearbyStopsOffline({
    required double lat,
    required double lng,
    double radiusMeters = 500,
  }) {
    return localDb.queryNearbyStopsOffline(
      lat: lat,
      lng: lng,
      radiusMeters: radiusMeters,
    );
  }

  Future<List<TransitStop>> fetchNearbyStopsOnline({
    required double lat,
    required double lng,
    double radiusMeters = 500,
  }) async {
    try {
      return await apiClient.fetchNearbyStops(
        lat: lat,
        lng: lng,
        radiusMeters: radiusMeters,
      );
    } catch (_) {
      return localDb.queryNearbyStopsOffline(
        lat: lat,
        lng: lng,
        radiusMeters: radiusMeters,
      );
    }
  }

  Future<TransitStop?> getStopDetails(String stopCode) async {
    try {
      return await apiClient.fetchStopDetails(stopCode);
    } catch (_) {
      return localDb.getStopByCodeOffline(stopCode);
    }
  }

  Future<TransitRouteDetails?> getRouteDetails(String routeCode) async {
    try {
      return await apiClient.fetchRouteDetails(routeCode);
    } catch (_) {
      return localDb.getRouteDetailsOffline(routeCode);
    }
  }

  Future<UnifiedSearchResult> searchAll(String query) async {
    final trimmed = query.trim();
    final localRoutes = await localDb.searchRoutesOffline(trimmed);
    final localStops = await localDb.searchStopsOffline(trimmed);
    if (trimmed.isEmpty) {
      return UnifiedSearchResult(routes: localRoutes, stops: localStops);
    }

    try {
      final remote = await apiClient.searchAll(trimmed);
      final mergedRoutes = <String, TransitRouteSummary>{
        for (final r in localRoutes) r.code: r,
        for (final r in remote.routes) r.code: r,
      };
      final mergedStops = <String, TransitStop>{
        for (final s in localStops) s.code: s,
        for (final s in remote.stops) s.code: s,
      };
      return UnifiedSearchResult(
        routes: mergedRoutes.values.toList(),
        stops: mergedStops.values.toList(),
      );
    } catch (_) {
      return UnifiedSearchResult(routes: localRoutes, stops: localStops);
    }
  }

  Future<CityConfig> fetchCityConfig([String city = 'jpa']) async {
    try {
      return await apiClient.fetchCityConfig(city);
    } catch (_) {
      return const CityConfig();
    }
  }

  Future<PunctualityStats?> fetchPunctuality(String routeCode) async {
    try {
      return await apiClient.fetchPunctuality(routeCode);
    } catch (_) {
      return null;
    }
  }

  Future<void> submitCommunityReport({
    required String routeCode,
    String? vehiclePrefix,
    String? stopCode,
    required String category,
    required String value,
    required String sessionId,
  }) async {
    await apiClient.submitReport(
      routeCode: routeCode,
      vehiclePrefix: vehiclePrefix,
      stopCode: stopCode,
      category: category,
      value: value,
      sessionId: sessionId,
    );
  }

  // Roteamento Multimodal (Ponto A -> Ponto B — exclusivamente via backend NestJS)
  Future<RoutePlanResponse> planMultimodalRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    DateTime? departureTime,
    String? originLabel,
    String? destLabel,
  }) {
    return apiClient.planRoute(
      originLat: originLat,
      originLng: originLng,
      destLat: destLat,
      destLng: destLng,
      departureTime: departureTime,
      originLabel: originLabel,
      destLabel: destLabel,
    );
  }

  Future<List<PlaceSuggestion>> searchPlaces(
    String query, {
    double? lat,
    double? lng,
  }) async {
    try {
      return await apiClient.searchPlaces(query, lat: lat, lng: lng);
    } catch (_) {
      // Fallback offline usando paradas do SQLite local
      final stops = await localDb.searchStopsOffline(query);
      return stops
          .take(8)
          .map(
            (s) => PlaceSuggestion(
              id: 'stop:${s.code}',
              title: s.displayLabel,
              subtitle: s.address,
              lat: s.lat,
              lng: s.lng,
              source: 'stop',
            ),
          )
          .toList();
    }
  }

  // Favoritos
  Future<List<FavoriteItem>> getFavorites() => localDb.getFavorites();
  Future<FavoriteItem> upsertFavorite(FavoriteItem item) =>
      localDb.upsertFavorite(item);
  Future<void> deleteFavorite(FavoriteKind kind, String refCode) =>
      localDb.deleteFavorite(kind, refCode);

  // Persistência do Modo Viagem
  Future<void> saveActiveTrip(Map<String, Object?> row) =>
      localDb.saveActiveTrip(row);
  Future<Map<String, Object?>?> loadActiveTrip() => localDb.loadActiveTrip();
  Future<void> clearActiveTrip() => localDb.clearActiveTrip();

  // Streaming Tempo Real & Presença
  void subscribeRouteRealtime(String routeCode) =>
      socketClient.subscribeRoute(routeCode);
  void unsubscribeRouteRealtime() => socketClient.unsubscribeCurrentRoute();
  void joinStopPresence(String stopCode, String sessionId) =>
      socketClient.joinStopPresence(stopCode, sessionId);
  void leaveStopPresence() => socketClient.leaveStopPresence();
  void sendCrowdsourcePing({
    required String ephemeralSessionId,
    required String routeCode,
    String? vehiclePrefix,
    required double lat,
    required double lng,
    double? speedKmh,
    double? accuracyMeters,
  }) =>
      socketClient.sendCrowdsourcePing(
        ephemeralSessionId: ephemeralSessionId,
        routeCode: routeCode,
        vehiclePrefix: vehiclePrefix,
        lat: lat,
        lng: lng,
        speedKmh: speedKmh,
        accuracyMeters: accuracyMeters,
      );

  Stream<VehiclesUpdateEvent> get liveVehiclesStream =>
      socketClient.vehiclesStream;
  Stream<StopPresenceEvent> get stopPresenceStream =>
      socketClient.stopPresenceStream;
  Stream<bool> get socketConnectionStream => socketClient.connectionStream;
}

Map<String, dynamic> _decodeJsonMap(String raw) =>
    jsonDecode(raw) as Map<String, dynamic>;
