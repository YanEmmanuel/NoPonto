import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../models/city_config.dart';
import '../models/planned_route.dart';
import '../models/sync_bundle.dart';
import '../models/transit_route.dart';
import '../models/transit_stop.dart';

class UnifiedSearchResult {
  const UnifiedSearchResult({
    required this.routes,
    required this.stops,
  });

  final List<TransitRouteSummary> routes;
  final List<TransitStop> stops;
}

/// Client HTTP (Dio) apontando EXCLUSIVAMENTE para a API NestJS do NoPonto.
class NoPontoApiClient {
  NoPontoApiClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 25),
                headers: const {'Accept': 'application/json'},
              ),
            );

  final Dio _dio;

  Future<SyncBundle?> fetchStaticBundle({String? currentVersion}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/sync/bundle',
      options: Options(
        headers: currentVersion != null
            ? {'If-None-Match': '"$currentVersion"'}
            : null,
        validateStatus: (status) => status == 200 || status == 304,
      ),
    );

    if (response.statusCode == 304 || response.data == null) {
      return null;
    }

    return SyncBundle.fromJson(response.data!);
  }

  Future<List<TransitStop>> fetchNearbyStops({
    required double lat,
    required double lng,
    double radiusMeters = 500,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/stops/nearby',
      queryParameters: {
        'lat': lat,
        'lng': lng,
        'radius': radiusMeters.round(),
      },
    );

    final rawStops = response.data?['stops'] as List<dynamic>? ?? const [];
    return rawStops
        .map((s) => TransitStop.fromJson(s as Map<String, dynamic>))
        .toList();
  }

  Future<TransitStop> fetchStopDetails(String stopCode) async {
    final encoded = Uri.encodeComponent(stopCode);
    final response = await _dio.get<Map<String, dynamic>>('/v1/stops/$encoded');
    return TransitStop.fromJson(response.data!);
  }

  Future<TransitRouteDetails> fetchRouteDetails(String routeCode) async {
    final encoded = Uri.encodeComponent(routeCode);
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/routes/$encoded',
    );
    return TransitRouteDetails.fromJson(response.data!);
  }

  Future<UnifiedSearchResult> searchAll(String query) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/search',
      queryParameters: {'q': query},
    );
    final data = response.data ?? const {};
    final routes = (data['routes'] as List<dynamic>? ?? const [])
        .map((r) => TransitRouteSummary.fromJson(r as Map<String, dynamic>))
        .toList();
    final stops = (data['stops'] as List<dynamic>? ?? const [])
        .map((s) => TransitStop.fromJson(s as Map<String, dynamic>))
        .toList();
    return UnifiedSearchResult(routes: routes, stops: stops);
  }

  Future<List<TransitRouteSummary>> searchRoutes(String query) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/routes',
      queryParameters: {'q': query},
    );
    final rawRoutes = response.data?['routes'] as List<dynamic>? ?? const [];
    return rawRoutes
        .map((r) => TransitRouteSummary.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<CityConfig> fetchCityConfig([String city = 'jpa']) async {
    final response = await _dio.get<Map<String, dynamic>>('/v1/cities/$city');
    return CityConfig.fromJson(response.data ?? const {});
  }

  Future<PunctualityStats> fetchPunctuality(String routeCode) async {
    final encoded = Uri.encodeComponent(routeCode);
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/routes/$encoded/punctuality',
    );
    return PunctualityStats.fromJson(response.data ?? const {});
  }

  Future<Map<String, dynamic>> submitReport({
    required String routeCode,
    String? vehiclePrefix,
    String? stopCode,
    required String category,
    required String value,
    required String sessionId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/v1/reports',
      data: {
        'routeCode': routeCode,
        if (vehiclePrefix != null) 'vehiclePrefix': vehiclePrefix,
        if (stopCode != null) 'stopCode': stopCode,
        'category': category,
        'value': value,
        'sessionId': sessionId,
      },
    );
    return response.data ?? const {};
  }

  /// POST /v1/routing/plan — Motor Multimodal Ponto A -> Ponto B
  Future<RoutePlanResponse> planRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    DateTime? departureTime,
    String? originLabel,
    String? destLabel,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/v1/routing/plan',
      data: {
        'originLat': originLat,
        'originLng': originLng,
        'destLat': destLat,
        'destLng': destLng,
        if (departureTime != null)
          'departureTime': departureTime.toUtc().toIso8601String(),
        if (originLabel != null) 'originLabel': originLabel,
        if (destLabel != null) 'destLabel': destLabel,
      },
    );
    return RoutePlanResponse.fromJson(response.data ?? const {});
  }

  /// GET /v1/routing/places — Autocomplete de endereços e locais via backend
  Future<List<PlaceSuggestion>> searchPlaces(
    String query, {
    double? lat,
    double? lng,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/routing/places',
      queryParameters: {
        'q': query,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
      },
    );
    final raw = response.data?['places'] as List<dynamic>? ?? const [];
    return raw
        .map((e) => PlaceSuggestion.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
