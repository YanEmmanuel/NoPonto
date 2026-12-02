import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:vector_map_tiles/vector_map_tiles.dart' as vmt;

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/cached_tile_provider.dart';
import '../../../core/utils/fast_stop_clusterer.dart';
import '../../../core/utils/freshness_helper.dart';
import '../../../core/utils/live_vehicle_motion_engine.dart';
import '../../../core/utils/polyline_interpolator.dart';
import '../../../core/utils/vector_map_style_provider.dart';
import '../../../data/models/favorite_item.dart';
import '../../../data/models/live_vehicle.dart';
import '../../../data/models/transit_route.dart';
import '../../routing/routing_provider.dart';
import '../../routing/widgets/guided_navigation_overlay.dart';
import '../../routing/widgets/route_options_sheet.dart';
import '../../routing/widgets/where_to_sheet.dart';
import '../../settings/app_settings_sheet.dart';
import '../../trip/trip_controller.dart';
import '../../trip/trip_copilot_overlay.dart';
import '../../updates/app_update_provider.dart';
import '../../updates/changelog_modal.dart';
import '../../updates/update_available_modal.dart';
import '../providers/app_providers.dart';
import '../widgets/bus_marker_3d.dart';
import '../widgets/floating_search_bar.dart';
import '../widgets/search_overlay_sheet.dart';
import '../widgets/transit_bottom_sheet.dart';

class _UserLocationPose {
  const _UserLocationPose({
    required this.lat,
    required this.lng,
    this.heading,
    this.speedMps = 0,
    this.hasFix = false,
  });

  final double lat;
  final double lng;
  final double? heading;
  final double speedMps;
  final bool hasFix;
}

class HomeMapScreen extends ConsumerStatefulWidget {
  const HomeMapScreen({super.key});

  @override
  ConsumerState<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends ConsumerState<HomeMapScreen>
    with SingleTickerProviderStateMixin {
  static const List<double> _uberDarkColorMatrix = <double>[
    0.55, -1.35, -0.14, 0, 244,
    -0.41, -0.41, -0.14, 0, 248,
    -0.41, -1.35, 0.84, 0, 254,
    0, 0, 0, 1, 0,
  ];

  static const List<double> _uberLightColorMatrix = <double>[
    0.94, 0.04, 0.02, 0, 4,
    0.03, 0.95, 0.02, 0, 4,
    0.02, 0.03, 0.96, 0, 4,
    0, 0, 0, 1, 0,
  ];

  final fm.MapController _mapController = fm.MapController();
  final CachedDiskTileProvider _cachedTileProvider = CachedDiskTileProvider();

  PolylineInterpolator? _polylineInterpolator;
  final LiveVehicleMotionEngine _motionEngine = LiveVehicleMotionEngine();

  final ValueNotifier<Map<String, InterpolatedPose>> _posesNotifier =
      ValueNotifier<Map<String, InterpolatedPose>>(const {});

  final ValueNotifier<double> _clusterZoomNotifier = ValueNotifier<double>(14.6);

  final ValueNotifier<String?> _followingVehicleNotifier =
      ValueNotifier<String?>(null);

  final ValueNotifier<_UserLocationPose> _userLocationNotifier =
      ValueNotifier<_UserLocationPose>(
    const _UserLocationPose(
      lat: AppConfig.defaultLat,
      lng: AppConfig.defaultLng,
    ),
  );

  String? get _followingVehiclePrefix => _followingVehicleNotifier.value;
  set _followingVehiclePrefix(String? value) {
    if (_followingVehicleNotifier.value != value) {
      _followingVehicleNotifier.value = value;
    }
  }

  bool _hasFocusedActiveRouteVehicles = false;
  bool _userTookCameraControl = false;
  bool _followUserLocation = false;
  int _lastUserGestureMs = 0;
  ll.LatLng? _lastKnownCameraCenter;
  ll.LatLng? _lastNearbyRefreshLocation;
  bool _isShowingStartupModal = false;

  late final Ticker _animationTicker;
  StreamSubscription<Position>? _positionStreamSub;
  Timer? _viewportDebounce;
  int _lastFramePushMs = 0;

  bool get _isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _animationTicker = createTicker(_onAnimationTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initLocation();
        ref.read(alightingAlarmServiceProvider).requestNotificationPermission();
        ref.read(appUpdateProvider.notifier).initialize();
      }
    });
  }

  @override
  void dispose() {
    _positionStreamSub?.cancel();
    _viewportDebounce?.cancel();
    _animationTicker.dispose();
    _posesNotifier.dispose();
    _clusterZoomNotifier.dispose();
    _followingVehicleNotifier.dispose();
    _userLocationNotifier.dispose();
    super.dispose();
  }

  Future<void> _presentPendingModals(AppUpdateState updateState) async {
    if (_isShowingStartupModal || !mounted) return;

    if (updateState.pendingChangelog != null) {
      _isShowingStartupModal = true;
      final changelog = updateState.pendingChangelog!;
      await ref.read(appUpdateProvider.notifier).markChangelogSeen();
      if (!mounted) {
        _isShowingStartupModal = false;
        return;
      }
      await showChangelogModal(context: context, changelog: changelog);
      _isShowingStartupModal = false;
      if (!mounted) return;
      final latestState = ref.read(appUpdateProvider);
      if (latestState.shouldPromptUpdate &&
          latestState.availableRelease != null) {
        await _presentPendingModals(latestState);
      }
      return;
    }

    if (updateState.shouldPromptUpdate &&
        updateState.availableRelease != null) {
      _isShowingStartupModal = true;
      final release = updateState.availableRelease!;
      final notifier = ref.read(appUpdateProvider.notifier);
      notifier.markUpdatePromptShown();
      await showUpdateAvailableModal(
        context: context,
        release: release,
        currentVersion: updateState.currentVersion,
        onSkipVersion: () => notifier.dismissVersion(release.version),
      );
      _isShowingStartupModal = false;
    }
  }

  double _safeCurrentZoom([double fallback = 14.6]) {
    try {
      return _mapController.camera.zoom;
    } catch (_) {
      return fallback;
    }
  }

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

    _lastKnownCameraCenter = ll.LatLng(lat, lng);
    try {
      _mapController.move(ll.LatLng(lat, lng), targetZoom);
    } catch (_) {}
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
    if (!_isMobilePlatform) {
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
        try {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (mounted && lastKnown != null) {
            _applyLiveUserPosition(lastKnown, initialFix: true);
          }
        } catch (_) {}

        try {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 6),
            ),
          );
          if (mounted) {
            _applyLiveUserPosition(pos, initialFix: true);
          }
        } catch (_) {
          if (mounted) {
            await ref.read(mapStateProvider.notifier).refreshNearbyStops();
          }
        }

        if (!mounted) return;
        _startLivePositionStream();
      } else {
        await ref.read(mapStateProvider.notifier).refreshNearbyStops();
      }
    } catch (_) {
      if (mounted) {
        await ref.read(mapStateProvider.notifier).refreshNearbyStops();
      }
    }
  }

  void _startLivePositionStream() {
    _positionStreamSub?.cancel();
    try {
      _positionStreamSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 3,
        ),
      ).listen(
        (pos) {
          if (!mounted) return;
          _applyLiveUserPosition(pos, initialFix: false);
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  void _applyLiveUserPosition(Position pos, {required bool initialFix}) {
    final validHeading =
        pos.heading.isFinite && pos.heading >= 0 ? pos.heading : null;
    final speedMps = pos.speed.isFinite && pos.speed > 0 ? pos.speed : 0.0;

    _userLocationNotifier.value = _UserLocationPose(
      lat: pos.latitude,
      lng: pos.longitude,
      heading: validHeading,
      speedMps: speedMps,
      hasFix: true,
    );

    final lastRefresh = _lastNearbyRefreshLocation;
    final movedMeters = lastRefresh == null
        ? double.infinity
        : PolylineInterpolator.haversineMeters(
            lastRefresh.latitude,
            lastRefresh.longitude,
            pos.latitude,
            pos.longitude,
          );

    if (initialFix || movedMeters >= 45) {
      _lastNearbyRefreshLocation = ll.LatLng(pos.latitude, pos.longitude);
      ref.read(mapStateProvider.notifier).updateUserLocation(
            pos.latitude,
            pos.longitude,
            heading: validHeading,
            accuracyMeters: pos.accuracy,
          );
    } else {
      ref.read(mapStateProvider.notifier).updateUserCoordinatesOnly(
            pos.latitude,
            pos.longitude,
            heading: validHeading,
            accuracyMeters: pos.accuracy,
          );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (initialFix && !_userTookCameraControl) {
      _moveCamera(pos.latitude, pos.longitude, zoom: 15.4);
    } else if (_followUserLocation &&
        _followingVehiclePrefix == null &&
        nowMs - _lastUserGestureMs >= 450) {
      _moveCamera(pos.latitude, pos.longitude);
    }
  }

  void _syncRouteLayer(TransitRouteDetails? route) {
    _hasFocusedActiveRouteVehicles = false;
    _userTookCameraControl = false;
    _followingVehiclePrefix = null;

    if (route == null || route.polylineCoordinates.length < 2) {
      _polylineInterpolator = null;
      _motionEngine.clear();
      _posesNotifier.value = const {};
      if (_animationTicker.isActive) _animationTicker.stop();
    } else {
      _motionEngine.clear();
      _polylineInterpolator = PolylineInterpolator(route.polylineCoordinates);
      final sortedStopDistances = route.stops
          .map((s) => s.distanceMeters)
          .toList()
        ..sort();
      _motionEngine.setStopDistances(sortedStopDistances);
      final mid =
          route.polylineCoordinates[route.polylineCoordinates.length ~/ 2];
      _moveCamera(
        mid[1],
        mid[0],
        zoom: 13.6,
        preserveCloserZoom: true,
      );
    }
  }

  void _updateVehicleTracks(List<LiveVehicle> vehicles, int pollingIntervalMs) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _motionEngine.syncVehicles(
      vehicles: vehicles,
      pollingIntervalMs: pollingIntervalMs,
      nowMs: nowMs,
    );

    _posesNotifier.value = _motionEngine.step(
      nowMs: nowMs,
      interpolator: _polylineInterpolator,
    );

    if (_motionEngine.isNotEmpty) {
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
    } else if (_motionEngine.isEmpty && _animationTicker.isActive) {
      _animationTicker.stop();
    }
  }

  void _onAnimationTick(Duration elapsed) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastFramePushMs < 16) return;
    _lastFramePushMs = nowMs;

    final nextPoses = _motionEngine.step(
      nowMs: nowMs,
      interpolator: _polylineInterpolator,
    );

    _posesNotifier.value = nextPoses;

    if (_followingVehiclePrefix != null && nowMs - _lastUserGestureMs >= 450) {
      final target = nextPoses[_followingVehiclePrefix!];
      if (target != null) {
        final currentZoom = _safeCurrentZoom();
        final nextCenter = ll.LatLng(target.lat, target.lng);
        _lastKnownCameraCenter = nextCenter;
        try {
          _mapController.move(nextCenter, currentZoom);
        } catch (_) {}
      }
    }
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
    try {
      return _mapController.camera.center;
    } catch (_) {}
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
    vmt.Style? vectorStyle,
  ) {
    final palette = context.npColors;
    final plannedItinerary = routingState.selectedItinerary;
    final isWaitingForBus = routingState.isWaitingAtStop;
    final hideStopClusters = routingState.isNavigating || routingState.hasPlan;
    final waitingVehiclePrefix =
        isWaitingForBus ? routingState.approachingBus.vehicle?.vehiclePrefix : null;
    final waitingBoardStop =
        isWaitingForBus ? routingState.activeGuidedLeg?.boardStop : null;
    final routePoints = plannedItinerary == null
        ? (mapState.selectedRoute?.polylineCoordinates
                .map((c) => ll.LatLng(c[1], c[0]))
                .toList() ??
            const <ll.LatLng>[])
        : const <ll.LatLng>[];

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
                  label: leg.shortNumber ?? 'BUS',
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

      if (routingState.isWaitingAtStop &&
          routingState.activeGuidedLeg?.boardStop != null) {
        final waitStop = routingState.activeGuidedLeg!.boardStop!;
        final approachEta = routingState.approachingBus.etaSeconds;
        final etaBadgeText = approachEta != null
            ? FreshnessHelper.formatEtaMinutes(approachEta)
            : null;
        plannedMarkers.add(
          fm.Marker(
            point: ll.LatLng(waitStop.lat, waitStop.lng),
            width: 110,
            height: 76,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (etaBadgeText != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: NoPontoColors.accentBlue,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                      boxShadow: const [
                        BoxShadow(color: Color(0x55000000), blurRadius: 8),
                      ],
                    ),
                    child: Text(
                      etaBadgeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: NoPontoColors.accentBlue.withValues(alpha: 0.22),
                    border: Border.all(
                      color: NoPontoColors.accentBlue,
                      width: 2.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.hail_rounded,
                    size: 20,
                    color: NoPontoColors.accentBlue,
                  ),
                ),
              ],
            ),
          ),
        );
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
      key: const ValueKey('noponto-main-map'),
      mapController: _mapController,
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

            final prev = _lastKnownCameraCenter;
            if (prev != null) {
              final movedLat = (camera.center.latitude - prev.latitude).abs();
              final movedLng = (camera.center.longitude - prev.longitude).abs();
              if (movedLat > 0.00012 || movedLng > 0.00012) {
                if (_followingVehiclePrefix != null) {
                  _followingVehiclePrefix = null;
                }
                if (_followUserLocation) {
                  _followUserLocation = false;
                }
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
        if (vectorStyle != null)
          RepaintBoundary(
            child: vmt.VectorTileLayer(
              key: ValueKey('noponto-vector-$isDark'),
              tileProviders: vectorStyle.providers,
              theme: vectorStyle.theme,
              sprites: vectorStyle.sprites,
              layerMode: vmt.VectorTileLayerMode.vector,
              maximumTileSubstitutionDifference: 3,
              fileCacheMaximumSizeInBytes: 60 * 1024 * 1024,
            ),
          )
        else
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
        if (!isWaitingForBus && plannedPolylines.isNotEmpty)
          RepaintBoundary(
            child: fm.PolylineLayer(polylines: plannedPolylines),
          )
        else if (!isWaitingForBus && routePoints.length >= 2)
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
        if (isWaitingForBus && waitingBoardStop != null)
          RepaintBoundary(
            child: ValueListenableBuilder<Map<String, InterpolatedPose>>(
              valueListenable: _posesNotifier,
              builder: (_, poses, __) {
                final busPose = waitingVehiclePrefix != null
                    ? poses[waitingVehiclePrefix]
                    : null;
                if (busPose == null) {
                  return const SizedBox.shrink();
                }

                List<ll.LatLng> approachPoints = const [];
                final interpolator = _polylineInterpolator;
                if (interpolator != null &&
                    !interpolator.isEmpty &&
                    waitingBoardStop.distanceMeters > busPose.distMeters + 15) {
                  approachPoints = interpolator
                      .sliceBetween(
                        busPose.distMeters,
                        waitingBoardStop.distanceMeters,
                      )
                      .map((c) => ll.LatLng(c[1], c[0]))
                      .toList();
                }

                if (approachPoints.length < 2) {
                  approachPoints = [
                    ll.LatLng(busPose.lat, busPose.lng),
                    ll.LatLng(waitingBoardStop.lat, waitingBoardStop.lng),
                  ];
                }

                return fm.PolylineLayer(
                  polylines: [
                    fm.Polyline(
                      points: approachPoints,
                      strokeWidth: 11.0,
                      color: NoPontoColors.accentBlue.withValues(alpha: 0.28),
                    ),
                    fm.Polyline(
                      points: approachPoints,
                      strokeWidth: 5.5,
                      color: NoPontoColors.accentBlue,
                    ),
                  ],
                );
              },
            ),
          ),
        if (plannedMarkers.isNotEmpty)
          RepaintBoundary(
            child: fm.MarkerLayer(markers: plannedMarkers),
          ),
        if (!hideStopClusters)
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
        RepaintBoundary(
          child: ValueListenableBuilder<_UserLocationPose>(
            valueListenable: _userLocationNotifier,
            builder: (_, pose, __) {
              final showHeading =
                  pose.heading != null && pose.speedMps >= 0.5;
              return fm.MarkerLayer(
                markers: [
                  fm.Marker(
                    point: ll.LatLng(pose.lat, pose.lng),
                    width: 48,
                    height: 48,
                    child: _LiveUserLocationDot(
                      headingDegrees: showHeading ? pose.heading : null,
                      hasLiveFix: pose.hasFix,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        RepaintBoundary(
          child: ValueListenableBuilder<Map<String, InterpolatedPose>>(
            valueListenable: _posesNotifier,
            builder: (_, poses, __) {
              if (poses.isEmpty) return const SizedBox.shrink();
              final entries = isWaitingForBus
                  ? (waitingVehiclePrefix != null &&
                          poses.containsKey(waitingVehiclePrefix)
                      ? [MapEntry(waitingVehiclePrefix, poses[waitingVehiclePrefix]!)]
                      : const <MapEntry<String, InterpolatedPose>>[])
                  : poses.entries.toList();
              if (entries.isEmpty) return const SizedBox.shrink();
              final now = DateTime.now();
              return fm.MarkerLayer(
                markers: entries.map((entry) {
                  final track = _motionEngine.trackFor(entry.key);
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

  @override
  Widget build(BuildContext context) {
    ref.watch(initialSyncProvider);

    final mapState = ref.watch(mapStateProvider);
    final routingState = ref.watch(routingProvider);
    final activeTrip = ref.watch(tripControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final vectorStyle = ref.watch(vectorMapStyleProvider(isDark)).valueOrNull;
    final palette = context.npColors;

    ref.listen<AppUpdateState>(appUpdateProvider, (previous, next) {
      if (next.pendingChangelog != null ||
          (next.shouldPromptUpdate && next.availableRelease != null)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _presentPendingModals(next);
          }
        });
      }
    });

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
              _buildMapWidget(mapState, routingState, isDark, vectorStyle),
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
                      onSettingsTap: () => showAppSettingsSheet(context),
                    ),
                  ),
                ),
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
                          _followUserLocation = true;
                          final pose = _userLocationNotifier.value;
                          _moveCamera(
                            pose.hasFix ? pose.lat : mapState.userLat,
                            pose.hasFix ? pose.lng : mapState.userLng,
                            zoom: 16.0,
                          );
                        },
                        child: const Icon(Icons.my_location_rounded, size: 22),
                      ),
                    ],
                  ),
                ),
              if (routingState.pickingTarget != null)
                const SizedBox.shrink()
              else if (routingState.isNavigating)
                Positioned(
                  left: isWide ? 16 : 0,
                  right: isWide ? null : 0,
                  bottom: 0,
                  width: isWide ? AppSpacing.maxOverlayWidth : null,
                  child: RepaintBoundary(
                    child: GuidedNavigationOverlay(
                      onFocusVehicle: (lat, lng, prefix) {
                        _followingVehiclePrefix = prefix;
                        _userTookCameraControl = false;
                        _moveCamera(
                          lat,
                          lng,
                          zoom: 15.8,
                          preserveCloserZoom: true,
                        );
                      },
                    ),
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
                      onPlanRouteToStop: (stop) {
                        _followingVehiclePrefix = null;
                        ref
                            .read(routingProvider.notifier)
                            .planRouteToStop(stop);
                      },
                      onFocusCoordinates: (lat, lng) {
                        _followingVehiclePrefix = null;
                        _userTookCameraControl = true;
                        _moveCamera(lat, lng, zoom: 16.0);
                      },
                      onOpenSettings: () => showAppSettingsSheet(context),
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

class _LiveUserLocationDot extends StatefulWidget {
  const _LiveUserLocationDot({
    this.headingDegrees,
    required this.hasLiveFix,
  });

  final double? headingDegrees;
  final bool hasLiveFix;

  @override
  State<_LiveUserLocationDot> createState() => _LiveUserLocationDotState();
}

class _LiveUserLocationDotState extends State<_LiveUserLocationDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (_, __) {
        final haloSize = widget.hasLiveFix
            ? 28.0 + (_pulseController.value * 14.0)
            : 26.0;
        final haloAlpha = widget.hasLiveFix
            ? 0.28 - (_pulseController.value * 0.14)
            : 0.2;

        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: haloSize,
              height: haloSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: NoPontoColors.accentBlue.withValues(alpha: haloAlpha),
              ),
            ),
            if (widget.headingDegrees != null)
              Transform.rotate(
                angle: (widget.headingDegrees! * math.pi) / 180,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    margin: const EdgeInsets.only(top: 5),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: NoPontoColors.accentBlue,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
              ),
            Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                color: NoPontoColors.accentBlue,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.6),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x55276EF1),
                    blurRadius: 8,
                  ),
                ],
              ),
            ),
          ],
        );
      },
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
