import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/cached_tile_provider.dart';
import '../../../core/utils/fast_stop_clusterer.dart';
import '../../../core/utils/freshness_helper.dart';
import '../../../core/utils/polyline_interpolator.dart';
import '../../../data/models/favorite_item.dart';
import '../../../data/models/live_vehicle.dart';
import '../../../data/models/transit_route.dart';
import '../../../data/models/transit_stop.dart';
import '../../routing/routing_provider.dart';
import '../../routing/widgets/guided_navigation_overlay.dart';
import '../../routing/widgets/route_options_sheet.dart';
import '../../routing/widgets/where_to_sheet.dart';
import '../../trip/trip_controller.dart';
import '../../trip/trip_copilot_overlay.dart';
import '../providers/app_providers.dart';
import '../widgets/bus_marker_3d.dart';
import '../widgets/floating_search_bar.dart';
import '../widgets/search_overlay_sheet.dart';
import '../widgets/transit_bottom_sheet.dart';

class _AnimatedVehicleTrack {
  _AnimatedVehicleTrack({
    required this.fromDistMeters,
    required this.toDistMeters,
    required this.fromLat,
    required this.fromLng,
    required this.toLat,
    required this.toLng,
    required this.bearing,
    required this.direction,
    required this.source,
    required this.lastSeenAt,
    required this.startedAtMs,
    required this.durationMs,
  });

  final double fromDistMeters;
  final double toDistMeters;
  final double fromLat;
  final double fromLng;
  final double toLat;
  final double toLng;
  final double bearing;
  final String direction;
  final String source;
  final DateTime lastSeenAt;
  final int startedAtMs;
  final int durationMs;
}

/// Tela principal Map-First de altíssima performance (60–120fps):
/// - Zero `setState` na árvore inteira durante animação: apenas os marcadores dos ônibus
///   atualizam via `ValueNotifier` dentro de `RepaintBoundary`.
/// - Camada única de tiles com cache local em disco (0ms no pan/zoom) e paleta colorida
///   Uber Dark (mar azul-meia-noite, parques verde-esmeralda, ruas slate) e Uber Light.
/// - Clustering O(N) em < 0,1ms (`FastStopClusterer`) + layout Material You 3 responsivo.
class HomeMapScreen extends ConsumerStatefulWidget {
  const HomeMapScreen({super.key});

  @override
  ConsumerState<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends ConsumerState<HomeMapScreen>
    with SingleTickerProviderStateMixin {
  static const _stopsSourceId = 'noponto-stops-source';
  static const _stopsClusterLayerId = 'noponto-stops-clusters';
  static const _stopsClusterCountLayerId = 'noponto-stops-cluster-count';
  static const _stopsLayerId = 'noponto-stops-layer';
  static const _routeSourceId = 'noponto-route-source';
  static const _routeLayerId = 'noponto-route-layer';
  static const _vehiclesSourceId = 'noponto-vehicles-source';
  static const _vehiclesLayerId = 'noponto-vehicles-layer';

  /// Matriz Uber Dark (invert + hue-rotate 180° calibrado):
  /// mantém água AZUL MEIA-NOITE, parques VERDE ESMERALDA, rodovias ÂMBAR
  /// e transforma o fundo claro em slate-navy escuro (#111720) — 1 único passe GPU.
  static const List<double> _uberDarkColorMatrix = <double>[
    0.55, -1.35, -0.14, 0, 244,
    -0.41, -0.41, -0.14, 0, 248,
    -0.41, -1.35, 0.84, 0, 254,
    0, 0, 0, 1, 0,
  ];

  /// Matriz Uber Light suave: reduz ruído visual deixando cores pastéis e limpas.
  static const List<double> _uberLightColorMatrix = <double>[
    0.94, 0.04, 0.02, 0, 4,
    0.03, 0.95, 0.02, 0, 4,
    0.02, 0.03, 0.96, 0, 4,
    0, 0, 0, 1, 0,
  ];

  MapLibreMapController? _mapController;
  final fm.MapController _desktopMapController = fm.MapController();
  final CachedDiskTileProvider _cachedTileProvider = CachedDiskTileProvider();
  bool _styleReady = false;

  PolylineInterpolator? _polylineInterpolator;
  final Map<String, _AnimatedVehicleTrack> _vehicleTracks = {};

  /// Isola os updates de 60fps APENAS na camada de ônibus (zero rebuild do mapa!).
  final ValueNotifier<Map<String, InterpolatedPose>> _posesNotifier =
      ValueNotifier<Map<String, InterpolatedPose>>(const {});

  /// Atualiza o zoom para re-agrupar clusters apenas quando muda >= 0.4 nível.
  final ValueNotifier<double> _clusterZoomNotifier = ValueNotifier<double>(14.6);

  /// Ônibus sendo seguido explicitamente (apenas quando o usuário toca no ônibus).
  final ValueNotifier<String?> _followingVehicleNotifier =
      ValueNotifier<String?>(null);

  String? get _followingVehiclePrefix => _followingVehicleNotifier.value;
  set _followingVehiclePrefix(String? value) {
    if (_followingVehicleNotifier.value != value) {
      _followingVehicleNotifier.value = value;
    }
  }

  /// Impede que updates de veículos roubem a câmera ou resetem o zoom do usuário.
  bool _hasFocusedActiveRouteVehicles = false;
  bool _userTookCameraControl = false;
  int _lastUserGestureMs = 0;
  ll.LatLng? _lastKnownCameraCenter;

  late final Ticker _animationTicker;
  Timer? _viewportDebounce;
  int _lastFramePushMs = 0;

  bool get _useDesktopFallbackMap =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  void initState() {
    super.initState();
    _animationTicker = createTicker(_onAnimationTick);
    _initLocation();
  }

  @override
  void dispose() {
    _viewportDebounce?.cancel();
    _animationTicker.dispose();
    _posesNotifier.dispose();
    _clusterZoomNotifier.dispose();
    _followingVehicleNotifier.dispose();
    super.dispose();
  }

  double _safeCurrentZoom([double fallback = 14.6]) {
    if (_useDesktopFallbackMap) {
      try {
        return _desktopMapController.camera.zoom;
      } catch (_) {
        return fallback;
      }
    }
    return _mapController?.cameraPosition?.zoom ?? fallback;
  }

  /// Move a câmera preservando o zoom atual quando [zoom] é nulo ou quando
  /// [preserveCloserZoom] é true e o usuário já está mais aproximado.
  void _moveCamera(
    double lat,
    double lng, {
    double? zoom,
    bool preserveCloserZoom = true,
  }) {
    final currentZoom = _safeCurrentZoom();
    final targetZoom = zoom == null
        ? currentZoom
        : (preserveCloserZoom ? math.max(currentZoom, zoom) : zoom);

    if (_useDesktopFallbackMap) {
      _lastKnownCameraCenter = ll.LatLng(lat, lng);
      _desktopMapController.move(ll.LatLng(lat, lng), targetZoom);
    } else {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(lat, lng), targetZoom),
      );
    }
  }

  void _scheduleViewportRefresh(
    double minLat,
    double maxLat,
    double minLng,
    double maxLng,
  ) {
    _viewportDebounce?.cancel();
    _viewportDebounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      ref.read(mapStateProvider.notifier).refreshViewportStops(
            minLat: minLat,
            maxLat: maxLat,
            minLng: minLng,
            maxLng: maxLng,
          );
    });
  }

  Future<void> _initLocation() async {
    if (_useDesktopFallbackMap) {
      await ref.read(mapStateProvider.notifier).refreshNearbyStops();
      _scheduleViewportRefresh(-7.18, -7.08, -34.92, -34.82);
      return;
    }

    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 6),
          ),
        );
        if (!mounted) return;
        await ref
            .read(mapStateProvider.notifier)
            .updateUserLocation(pos.latitude, pos.longitude);
        if (!_userTookCameraControl) {
          _moveCamera(pos.latitude, pos.longitude, zoom: 15.2);
        }
      } else {
        await ref.read(mapStateProvider.notifier).refreshNearbyStops();
      }
    } catch (_) {
      if (mounted) {
        await ref.read(mapStateProvider.notifier).refreshNearbyStops();
      }
    }
  }

  Future<void> _onStyleLoaded() async {
    final controller = _mapController;
    if (controller == null) return;
    _styleReady = true;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    await controller.addSource(
      _routeSourceId,
      const GeojsonSourceProperties(
        data: {'type': 'FeatureCollection', 'features': []},
      ),
    );
    await controller.addLineLayer(
      _routeSourceId,
      _routeLayerId,
      LineLayerProperties(
        lineColor: isDark ? '#3B82F6' : '#276EF1',
        lineWidth: 5.5,
        lineJoin: 'round',
        lineCap: 'round',
      ),
    );

    await controller.addSource(
      _stopsSourceId,
      const GeojsonSourceProperties(
        data: {'type': 'FeatureCollection', 'features': []},
        cluster: true,
        clusterRadius: 50,
        clusterMaxZoom: 15,
      ),
    );
    await controller.addCircleLayer(
      _stopsSourceId,
      _stopsClusterLayerId,
      CircleLayerProperties(
        circleRadius: 15.0,
        circleColor: isDark ? '#1B232F' : '#111315',
        circleStrokeColor: isDark ? '#06C167' : '#FFFFFF',
        circleStrokeWidth: 2.0,
      ),
      filter: const ['has', 'point_count'],
    );
    await controller.addSymbolLayer(
      _stopsSourceId,
      _stopsClusterCountLayerId,
      const SymbolLayerProperties(
        textField: ['get', 'point_count_abbreviated'],
        textSize: 12.0,
        textColor: '#FFFFFF',
      ),
      filter: const ['has', 'point_count'],
    );
    await controller.addCircleLayer(
      _stopsSourceId,
      _stopsLayerId,
      CircleLayerProperties(
        circleRadius: 6.5,
        circleColor: isDark ? '#F8FAFC' : '#111315',
        circleStrokeColor: isDark ? '#111720' : '#FFFFFF',
        circleStrokeWidth: 2.0,
      ),
      filter: const ['!', ['has', 'point_count']],
    );

    await controller.addSource(
      _vehiclesSourceId,
      const GeojsonSourceProperties(
        data: {'type': 'FeatureCollection', 'features': []},
      ),
    );
    await controller.addCircleLayer(
      _vehiclesSourceId,
      _vehiclesLayerId,
      const CircleLayerProperties(
        circleRadius: 9.0,
        circleColor: '#06C167',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2.8,
      ),
    );

    final state = ref.read(mapStateProvider);
    await _syncStopsLayer(state.mapStops);
    await _syncRouteLayer(state.selectedRoute);
    _updateVehicleTracks(state.liveVehicles, state.pollingIntervalMs);
  }

  Future<void> _syncStopsLayer(List<TransitStop> stops) async {
    if (_useDesktopFallbackMap || !_styleReady || _mapController == null) {
      return;
    }
    final features = stops
        .map(
          (s) => {
            'type': 'Feature',
            'id': s.code,
            'geometry': {
              'type': 'Point',
              'coordinates': [s.lng, s.lat],
            },
            'properties': {
              'code': s.code,
              'name': s.displayLabel,
            },
          },
        )
        .toList();

    await _mapController!.setGeoJsonSource(_stopsSourceId, {
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  Future<void> _syncRouteLayer(TransitRouteDetails? route) async {
    _hasFocusedActiveRouteVehicles = false;
    _userTookCameraControl = false;
    _followingVehiclePrefix = null;

    if (route == null || route.polylineCoordinates.length < 2) {
      _polylineInterpolator = null;
      _vehicleTracks.clear();
      _posesNotifier.value = const {};
      if (_animationTicker.isActive) _animationTicker.stop();
    } else {
      _polylineInterpolator = PolylineInterpolator(route.polylineCoordinates);
      final mid =
          route.polylineCoordinates[route.polylineCoordinates.length ~/ 2];
      _moveCamera(
        mid[1],
        mid[0],
        zoom: 13.6,
        preserveCloserZoom: true,
      );
    }

    if (_useDesktopFallbackMap || !_styleReady || _mapController == null) {
      return;
    }

    if (route == null || route.polylineCoordinates.length < 2) {
      await _mapController!.setGeoJsonSource(_routeSourceId, {
        'type': 'FeatureCollection',
        'features': [],
      });
      await _mapController!.setGeoJsonSource(_vehiclesSourceId, {
        'type': 'FeatureCollection',
        'features': [],
      });
      return;
    }

    await _mapController!.setGeoJsonSource(_routeSourceId, {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'LineString',
            'coordinates': route.polylineCoordinates,
          },
          'properties': {'code': route.summary.code},
        },
      ],
    });
  }

  void _updateVehicleTracks(List<LiveVehicle> vehicles, int pollingIntervalMs) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final activePrefixes = vehicles.map((v) => v.vehiclePrefix).toSet();
    final currentPoses = Map<String, InterpolatedPose>.from(_posesNotifier.value);

    _vehicleTracks.removeWhere((key, _) => !activePrefixes.contains(key));
    currentPoses.removeWhere((key, _) => !activePrefixes.contains(key));

    for (final v in vehicles) {
      final prevPose = currentPoses[v.vehiclePrefix];
      double fromDist = prevPose?.distMeters ?? v.distMeters;
      double toDist = v.distMeters;

      final delta = toDist - fromDist;
      if (delta < 0 && delta > -80) {
        toDist = fromDist;
      } else if (delta.abs() > 500) {
        fromDist = toDist;
      }

      _vehicleTracks[v.vehiclePrefix] = _AnimatedVehicleTrack(
        fromDistMeters: fromDist,
        toDistMeters: toDist,
        fromLat: prevPose?.lat ?? v.lat,
        fromLng: prevPose?.lng ?? v.lng,
        toLat: v.lat,
        toLng: v.lng,
        bearing: v.bearing,
        direction: v.direction,
        source: v.source,
        lastSeenAt: v.lastSeenAt,
        startedAtMs: nowMs,
        durationMs: pollingIntervalMs.clamp(2000, 12000),
      );
    }

    _posesNotifier.value = currentPoses;

    if (_vehicleTracks.isNotEmpty) {
      // Centraliza no 1º ônibus NO MÁXIMO UMA VEZ ao abrir uma linha, e SOMENTE se o
      // usuário ainda não moveu nem deu zoom no mapa. Nunca re-captura a câmera depois!
      if (!_hasFocusedActiveRouteVehicles &&
          !_userTookCameraControl &&
          vehicles.isNotEmpty) {
        _hasFocusedActiveRouteVehicles = true;
        final first = vehicles.first;
        _moveCamera(
          first.lat,
          first.lng,
          zoom: 15.0,
          preserveCloserZoom: true,
        );
      }
      if (!_animationTicker.isActive) {
        _animationTicker.start();
      }
    } else if (_vehicleTracks.isEmpty && _animationTicker.isActive) {
      _animationTicker.stop();
      _pushVehiclesGeoJson();
    }
  }

  /// Loop suave a 60fps SEM `setState` na tela inteira — atualiza somente `_posesNotifier`.
  void _onAnimationTick(Duration elapsed) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastFramePushMs < 16) return;
    _lastFramePushMs = nowMs;

    final interpolator = _polylineInterpolator;
    final nextPoses = <String, InterpolatedPose>{};

    for (final entry in _vehicleTracks.entries) {
      final track = entry.value;
      final linearT = ((nowMs - track.startedAtMs) / track.durationMs)
          .clamp(0.0, 1.0);
      final easedT = Curves.easeOutCubic.transform(linearT);

      if (interpolator != null && !interpolator.isEmpty) {
        final dist = track.fromDistMeters +
            (track.toDistMeters - track.fromDistMeters) * easedT;
        nextPoses[entry.key] = interpolator.sampleAtDistance(dist);
      } else {
        nextPoses[entry.key] = PolylineInterpolator.lerpLatLng(
          fromLat: track.fromLat,
          fromLng: track.fromLng,
          toLat: track.toLat,
          toLng: track.toLng,
          t: easedT,
          fallbackBearing: track.bearing,
        );
      }
    }

    _posesNotifier.value = nextPoses;

    if (_useDesktopFallbackMap) {
      // Só move a câmera se o usuário tocou explicitamente para seguir um ônibus
      // E não está fazendo gesto de zoom/pan no momento — sempre mantendo o zoom exato!
      if (_followingVehiclePrefix != null &&
          nowMs - _lastUserGestureMs >= 450) {
        final target = nextPoses[_followingVehiclePrefix!];
        if (target != null) {
          final currentZoom = _safeCurrentZoom();
          final nextCenter = ll.LatLng(target.lat, target.lng);
          _lastKnownCameraCenter = nextCenter;
          _desktopMapController.move(nextCenter, currentZoom);
        }
      }
    } else {
      _pushVehiclesGeoJson();
    }
  }

  void _pushVehiclesGeoJson() {
    if (_useDesktopFallbackMap || !_styleReady || _mapController == null) {
      return;
    }
    final features = _posesNotifier.value.entries
        .map(
          (entry) => {
            'type': 'Feature',
            'id': entry.key,
            'geometry': {
              'type': 'Point',
              'coordinates': [entry.value.lng, entry.value.lat],
            },
            'properties': {
              'prefix': entry.key,
              'bearing': entry.value.bearing,
            },
          },
        )
        .toList();

    _mapController!.setGeoJsonSource(_vehiclesSourceId, {
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  void _openSearchSheet({String initialQuery = ''}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SearchOverlaySheet(
        initialQuery: initialQuery,
        onRouteSelected: (routeCode) {
          ref.read(routingProvider.notifier).clearRouting();
          ref.read(mapStateProvider.notifier).selectRoute(routeCode);
        },
        onStopSelected: (stop) {
          _followingVehiclePrefix = null;
          ref.read(mapStateProvider.notifier).selectStop(stop);
          _moveCamera(stop.lat, stop.lng, zoom: 16.0);
        },
      ),
    );
  }

  void _openWhereToSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const WhereToSheet(),
    );
  }

  ll.LatLng _safeCurrentCenter(MapUiState mapState) {
    if (_useDesktopFallbackMap) {
      try {
        return _desktopMapController.camera.center;
      } catch (_) {}
    }
    return ll.LatLng(mapState.userLat, mapState.userLng);
  }

  Future<void> _onFavoriteTap(FavoriteItem fav) async {
    if (fav.kind == FavoriteKind.route) {
      await ref.read(mapStateProvider.notifier).selectRoute(fav.refCode);
    } else {
      _followingVehiclePrefix = null;
      final stop = await ref
          .read(mapStateProvider.notifier)
          .selectStopByCode(fav.refCode);
      if (stop != null) {
        _moveCamera(stop.lat, stop.lng, zoom: 16.0);
      }
    }
  }

  Widget _buildMapWidget(
    MapUiState mapState,
    RoutingUiState routingState,
    bool isDark,
  ) {
    final palette = context.npColors;

    if (_useDesktopFallbackMap) {
      final plannedItinerary = routingState.selectedItinerary;
      final routePoints = plannedItinerary == null
          ? (mapState.selectedRoute?.polylineCoordinates
                  .map((c) => ll.LatLng(c[1], c[0]))
                  .toList() ??
              const <ll.LatLng>[])
          : const <ll.LatLng>[];

      // Polilinhas multimodais (caminhada tracejada cinza + ônibus sólido colorido)
      final plannedPolylines = <fm.Polyline>[];
      final plannedMarkers = <fm.Marker>[];
      if (plannedItinerary != null) {
        var transitColorIdx = 0;
        for (final leg in plannedItinerary.legs) {
          final pts = leg.polyline.map((c) => ll.LatLng(c[1], c[0])).toList();
          if (pts.length < 2) continue;
          if (leg.isWalk) {
            plannedPolylines.add(
              fm.Polyline(
                points: pts,
                strokeWidth: 4.0,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                pattern: const fm.StrokePattern.dotted(spacingFactor: 1.8),
              ),
            );
          } else {
            final color = transitColorIdx == 0
                ? palette.routeActiveColor
                : NoPontoColors.accentGreen;
            transitColorIdx += 1;
            plannedPolylines.add(
              fm.Polyline(
                points: pts,
                strokeWidth: 9.0,
                color: color.withValues(alpha: 0.25),
              ),
            );
            plannedPolylines.add(
              fm.Polyline(
                points: pts,
                strokeWidth: 5.0,
                color: color,
              ),
            );

            if (leg.boardStop != null) {
              plannedMarkers.add(
                fm.Marker(
                  point: ll.LatLng(leg.boardStop!.lat, leg.boardStop!.lng),
                  width: 34,
                  height: 34,
                  child: _RoutePinBadge(
                    label: leg.shortNumber ?? '🚌',
                    color: color,
                  ),
                ),
              );
            }
            if (leg.alightStop != null) {
              plannedMarkers.add(
                fm.Marker(
                  point: ll.LatLng(leg.alightStop!.lat, leg.alightStop!.lng),
                  width: 24,
                  height: 24,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: color, width: 3),
                    ),
                  ),
                ),
              );
            }
          }
        }

        if (routingState.plan != null) {
          plannedMarkers.add(
            fm.Marker(
              point: ll.LatLng(
                routingState.plan!.originLat,
                routingState.plan!.originLng,
              ),
              width: 30,
              height: 30,
              child: const _RoutePinBadge(
                label: 'A',
                color: NoPontoColors.accentGreen,
              ),
            ),
          );
          plannedMarkers.add(
            fm.Marker(
              point: ll.LatLng(
                routingState.plan!.destLat,
                routingState.plan!.destLng,
              ),
              width: 30,
              height: 30,
              child: const _RoutePinBadge(
                label: 'B',
                color: NoPontoColors.accentBlue,
              ),
            ),
          );
        }
      }

      return fm.FlutterMap(
        key: const ValueKey('noponto-desktop-map'),
        mapController: _desktopMapController,
        options: fm.MapOptions(
          initialCenter: ll.LatLng(mapState.userLat, mapState.userLng),
          initialZoom: 14.6,
          maxZoom: 18.0,
          minZoom: 11.0,
          backgroundColor: palette.mapBackground,
          interactionOptions: const fm.InteractionOptions(
            flags: fm.InteractiveFlag.all & ~fm.InteractiveFlag.rotate,
          ),
          onPositionChanged: (camera, hasGesture) {
            if (hasGesture) {
              _lastUserGestureMs = DateTime.now().millisecondsSinceEpoch;
              _userTookCameraControl = true;

              // Se o usuário arrastou (pan) o mapa para qualquer lado, solta o follow na hora.
              // Se apenas deu zoom (scroll/pinch), mantém o zoom escolhido sem voltar!
              final prev = _lastKnownCameraCenter;
              if (prev != null && _followingVehiclePrefix != null) {
                final movedLat = (camera.center.latitude - prev.latitude).abs();
                final movedLng = (camera.center.longitude - prev.longitude).abs();
                if (movedLat > 0.00012 || movedLng > 0.00012) {
                  _followingVehiclePrefix = null;
                }
              }
            }
            _lastKnownCameraCenter = camera.center;

            if ((camera.zoom - _clusterZoomNotifier.value).abs() >= 0.45) {
              _clusterZoomNotifier.value = camera.zoom;
            }
            final b = camera.visibleBounds;
            _scheduleViewportRefresh(b.south, b.north, b.west, b.east);
          },
        ),
        children: [
          // 1. Camada ÚNICA rápida com cache em disco + paleta colorida Uber (1 passe GPU)
          RepaintBoundary(
            child: ColorFiltered(
              colorFilter: ColorFilter.matrix(
                isDark ? _uberDarkColorMatrix : _uberLightColorMatrix,
              ),
              child: fm.TileLayer(
                urlTemplate: AppConfig.desktopColorfulTileUrl,
                tileProvider: _cachedTileProvider,
                maxNativeZoom: 18,
                keepBuffer: 2,
                panBuffer: 1,
                tileDisplay: const fm.TileDisplay.instantaneous(),
              ),
            ),
          ),

          // 2. Traçado colorido da rota selecionada OU rota multimodal Ponto A -> Ponto B
          if (plannedPolylines.isNotEmpty)
            RepaintBoundary(
              child: fm.PolylineLayer(polylines: plannedPolylines),
            )
          else if (routePoints.length >= 2)
            RepaintBoundary(
              child: fm.PolylineLayer(
                polylines: [
                  fm.Polyline(
                    points: routePoints,
                    strokeWidth: 9.0,
                    color: palette.routeActiveColor.withValues(alpha: 0.25),
                  ),
                  fm.Polyline(
                    points: routePoints,
                    strokeWidth: 4.5,
                    color: palette.routeActiveColor,
                  ),
                ],
              ),
            ),

          if (plannedMarkers.isNotEmpty)
            RepaintBoundary(
              child: fm.MarkerLayer(markers: plannedMarkers),
            ),

          // 3. Radar de Paradas com clustering ultra-rápido O(N) (< 0,1ms)
          RepaintBoundary(
            child: ValueListenableBuilder<double>(
              valueListenable: _clusterZoomNotifier,
              builder: (_, zoom, __) {
                final clusters = FastStopClusterer.cluster(
                  stops: mapState.mapStops,
                  zoom: zoom,
                );
                return fm.MarkerLayer(
                  markers: [
                    // Localização do usuário (ponto azul pulsante estilo Google/Uber)
                    fm.Marker(
                      point: ll.LatLng(mapState.userLat, mapState.userLng),
                      width: 24,
                      height: 24,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: NoPontoColors.accentBlue.withValues(alpha: 0.22),
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: NoPontoColors.accentBlue,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.4),
                          ),
                        ),
                      ),
                    ),
                    ...clusters.map((item) {
                      if (item.isCluster) {
                        return fm.Marker(
                          point: ll.LatLng(item.lat, item.lng),
                          width: 36,
                          height: 36,
                          child: GestureDetector(
                            onTap: () {
                              _followingVehiclePrefix = null;
                              _userTookCameraControl = true;
                              _moveCamera(
                                item.lat,
                                item.lng,
                                zoom: (zoom + 1.5).clamp(12.0, 17.0),
                                preserveCloserZoom: false,
                              );
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: palette.cardSurfaceElevated,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: palette.liveGreen,
                                  width: 2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x44000000),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${item.stops.length}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      final stop = item.singleStop;
                      final selected = mapState.activeStop?.code == stop.code;
                      return fm.Marker(
                        point: ll.LatLng(stop.lat, stop.lng),
                        width: selected ? 26 : 18,
                        height: selected ? 26 : 18,
                        child: GestureDetector(
                          onTap: () => ref
                              .read(mapStateProvider.notifier)
                              .selectStop(stop),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            decoration: BoxDecoration(
                              color: selected
                                  ? palette.liveGreen
                                  : palette.pillSurface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? Colors.white
                                    : palette.transitBlue,
                                width: selected ? 2.8 : 2.2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x40000000),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
          ),

          // 4. Ônibus 3D interpolados a 60fps isolados em ValueListenableBuilder + RepaintBoundary
          RepaintBoundary(
            child: ValueListenableBuilder<Map<String, InterpolatedPose>>(
              valueListenable: _posesNotifier,
              builder: (_, poses, __) {
                if (poses.isEmpty) return const SizedBox.shrink();
                final now = DateTime.now();
                return fm.MarkerLayer(
                  markers: poses.entries.map((entry) {
                    final track = _vehicleTracks[entry.key];
                    final source = track?.source ?? 'official';
                    final freshness = FreshnessHelper.resolveLevel(
                      track?.lastSeenAt,
                      now,
                      source: source,
                    );
                    return fm.Marker(
                      point: ll.LatLng(entry.value.lat, entry.value.lng),
                      width: 96,
                      height: 78,
                      child: BusMarker3D(
                        bearing: entry.value.bearing,
                        label: entry.key,
                        freshness: freshness,
                        isSimulated: source == 'simulated',
                        isSelected: _followingVehiclePrefix == entry.key,
                        onTap: () {
                          if (_followingVehiclePrefix == entry.key) {
                            _followingVehiclePrefix = null;
                          } else {
                            _followingVehiclePrefix = entry.key;
                            // Mantém exatamente o zoom atual escolhido pelo usuário
                            _moveCamera(entry.value.lat, entry.value.lng);
                          }
                        },
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ],
      );
    }

    return MapLibreMap(
      key: ValueKey<bool>(isDark),
      styleString:
          isDark ? AppConfig.mapOledDarkStyleUrl : AppConfig.mapLightStyleUrl,
      initialCameraPosition: CameraPosition(
        target: LatLng(mapState.userLat, mapState.userLng),
        zoom: 14.8,
      ),
      myLocationEnabled: true,
      myLocationTrackingMode: MyLocationTrackingMode.none,
      trackCameraPosition: true,
      compassEnabled: false,
      onCameraIdle: () {
        if (_hasFocusedActiveRouteVehicles) {
          _userTookCameraControl = true;
        }
      },
      onMapCreated: (controller) {
        _mapController = controller;
        _styleReady = false;
      },
      onStyleLoadedCallback: _onStyleLoaded,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(initialSyncProvider);

    final mapState = ref.watch(mapStateProvider);
    final routingState = ref.watch(routingProvider);
    final activeTrip = ref.watch(tripControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.npColors;

    ref.listen<RoutingUiState>(routingProvider, (previous, next) {
      final prevPlan = previous?.plan;
      final nextPlan = next.plan;
      if (nextPlan != null &&
          (prevPlan != nextPlan ||
              previous?.selectedItineraryIndex != next.selectedItineraryIndex)) {
        final midLat = (nextPlan.originLat + nextPlan.destLat) / 2;
        final midLng = (nextPlan.originLng + nextPlan.destLng) / 2;
        _followingVehiclePrefix = null;
        _moveCamera(midLat, midLng, zoom: 13.4, preserveCloserZoom: false);
      }
    });

    ref.listen<MapUiState>(mapStateProvider, (previous, next) {
      if (previous?.mapStops != next.mapStops) {
        _syncStopsLayer(next.mapStops);
      }
      if (previous?.selectedRoute?.summary.code !=
          next.selectedRoute?.summary.code) {
        _syncRouteLayer(next.selectedRoute);
      }
      if (previous?.liveVehicles != next.liveVehicles) {
        _updateVehicleTracks(next.liveVehicles, next.pollingIntervalMs);
      }
    });

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 760;

          return Stack(
            children: [
              // 1. Mapa full-screen colorido (Uber Dark & Uber Light)
              _buildMapWidget(mapState, routingState, isDark),

              // 1b. Mira central quando o usuário escolhe "Definir local no mapa"
              if (routingState.pickingTarget != null) ...[
                IgnorePointer(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: palette.pillSurface,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x44000000),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Text(
                            routingState.pickingTarget == MapPickTarget.origin
                                ? 'Arraste o mapa para marcar a ORIGEM'
                                : 'Arraste o mapa para marcar o DESTINO',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Icon(
                          Icons.location_on_rounded,
                          size: 42,
                          color: routingState.pickingTarget ==
                                  MapPickTarget.origin
                              ? NoPontoColors.accentGreen
                              : NoPontoColors.accentBlue,
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: palette.sheetSurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSheet),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x44000000),
                              blurRadius: 20,
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            TextButton(
                              onPressed: () => ref
                                  .read(routingProvider.notifier)
                                  .cancelMapPicking(),
                              child: const Text('Cancelar'),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton.icon(
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: Text(
                                  routingState.pickingTarget ==
                                          MapPickTarget.origin
                                      ? 'Confirmar origem'
                                      : 'Confirmar destino',
                                ),
                                onPressed: () {
                                  final center = _safeCurrentCenter(mapState);
                                  ref
                                      .read(routingProvider.notifier)
                                      .confirmMapPick(
                                        center.latitude,
                                        center.longitude,
                                      );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              // 2. Barra de busca orgânica Material You 3 + pílulas de favoritos
              if (routingState.pickingTarget == null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: isWide ? null : 0,
                  width: isWide ? AppSpacing.maxOverlayWidth : null,
                  child: RepaintBoundary(
                    child: FloatingSearchBar(
                      onSearchTap: () => _openSearchSheet(),
                      onWhereToTap: _openWhereToSheet,
                      onFavoriteTap: _onFavoriteTap,
                      onStarterHintTap: (q) =>
                          _openSearchSheet(initialQuery: q),
                    ),
                  ),
                ),

              // 3. Banner discreto de Modo Offline
              if (mapState.isOffline)
                Positioned(
                  top: MediaQuery.of(context).padding.top + 118,
                  left: 16,
                  right: isWide ? null : 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: palette.cardSurfaceElevated,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wifi_off_rounded, size: 14),
                        SizedBox(width: 6),
                        Text(
                          'Modo offline · Exibindo horários programados',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // 4. Chip discreto "Seguindo ônibus" + botão orgânico de centralizar no usuário
              if (activeTrip == null)
                Positioned(
                  right: 18,
                  bottom: isWide
                      ? 24
                      : MediaQuery.of(context).size.height * 0.27,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ValueListenableBuilder<String?>(
                        valueListenable: _followingVehicleNotifier,
                        builder: (_, following, __) {
                          if (following == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActionChip(
                              avatar: Icon(
                                Icons.gps_fixed_rounded,
                                size: 16,
                                color: palette.liveGreen,
                              ),
                              label: Text('Seguindo $following · Soltar'),
                              backgroundColor: palette.pillSurface,
                              side: BorderSide.none,
                              shape: const StadiumBorder(),
                              onPressed: () {
                                _followingVehiclePrefix = null;
                                _userTookCameraControl = true;
                              },
                            ),
                          );
                        },
                      ),
                      FloatingActionButton(
                        heroTag: 'recenter-btn',
                        elevation: 3,
                        backgroundColor: palette.pillSurface,
                        foregroundColor:
                            Theme.of(context).colorScheme.onSurface,
                        shape: const CircleBorder(),
                        onPressed: () {
                          _followingVehiclePrefix = null;
                          _userTookCameraControl = true;
                          _moveCamera(
                            mapState.userLat,
                            mapState.userLng,
                            zoom: 15.5,
                          );
                        },
                        child: const Icon(Icons.my_location_rounded, size: 22),
                      ),
                    ],
                  ),
                ),

              // 5. Navegação Guiada / Opções Multimodais A->B / Copiloto / Gaveta 3 níveis
              if (routingState.pickingTarget != null)
                const SizedBox.shrink()
              else if (routingState.isNavigating)
                Positioned(
                  left: isWide ? 16 : 0,
                  right: isWide ? null : 0,
                  bottom: 0,
                  width: isWide ? AppSpacing.maxOverlayWidth : null,
                  child: const RepaintBoundary(
                    child: GuidedNavigationOverlay(),
                  ),
                )
              else if (routingState.hasPlan || routingState.isLoading)
                Positioned(
                  top: isWide ? 116 : 0,
                  left: isWide ? 16 : 0,
                  right: isWide ? null : 0,
                  bottom: isWide ? 16 : 0,
                  width: isWide ? AppSpacing.maxOverlayWidth : null,
                  child: RepaintBoundary(
                    child: RouteOptionsSheet(
                      isDesktopRail: isWide,
                      onEditOriginDestination: _openWhereToSheet,
                    ),
                  ),
                )
              else if (activeTrip != null)
                Positioned(
                  left: isWide ? 16 : 0,
                  right: isWide ? null : 0,
                  bottom: 0,
                  width: isWide ? AppSpacing.maxOverlayWidth : null,
                  child: const RepaintBoundary(child: TripCopilotOverlay()),
                )
              else
                Positioned(
                  top: isWide ? 116 : 0,
                  left: isWide ? 16 : 0,
                  right: isWide ? null : 0,
                  bottom: isWide ? 16 : 0,
                  width: isWide ? AppSpacing.maxOverlayWidth : null,
                  child: RepaintBoundary(
                    child: TransitBottomSheet(
                      isDesktopRail: isWide,
                      onSelectRoute: (routeCode) {
                        ref
                            .read(mapStateProvider.notifier)
                            .selectRoute(routeCode);
                      },
                      onSelectStop: (stop) {
                        _followingVehiclePrefix = null;
                        ref.read(mapStateProvider.notifier).selectStop(stop);
                        _moveCamera(stop.lat, stop.lng, zoom: 16.0);
                      },
                      onFocusStopOnMap: (stop) {
                        _followingVehiclePrefix = null;
                        _moveCamera(stop.lat, stop.lng, zoom: 16.3);
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RoutePinBadge extends StatelessWidget {
  const _RoutePinBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 8),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
