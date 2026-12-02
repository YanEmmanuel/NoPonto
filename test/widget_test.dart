import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:noponto/app.dart';
import 'package:noponto/core/utils/fast_stop_clusterer.dart';
import 'package:noponto/core/utils/favorite_icon_helper.dart';
import 'package:noponto/core/utils/freshness_helper.dart';
import 'package:noponto/core/utils/live_vehicle_motion_engine.dart';
import 'package:noponto/core/utils/polyline_interpolator.dart';
import 'package:noponto/data/local/local_sqlite_database.dart';
import 'package:noponto/data/models/favorite_item.dart';
import 'package:noponto/data/models/live_vehicle.dart';
import 'package:noponto/data/models/planned_route.dart';
import 'package:noponto/data/models/sync_bundle.dart';
import 'package:noponto/data/models/transit_route.dart';
import 'package:noponto/data/models/transit_stop.dart';
import 'package:noponto/features/map/providers/app_providers.dart';
import 'package:noponto/features/routing/approaching_bus_evaluator.dart';
import 'package:noponto/features/routing/routing_provider.dart';
import 'package:noponto/features/routing/widgets/guided_navigation_overlay.dart';
import 'package:noponto/features/trip/alighting_alarm_service.dart';
import 'package:noponto/features/trip/trip_state.dart';
import 'package:noponto/features/updates/app_changelog.dart';
import 'package:noponto/features/updates/app_update_provider.dart';
import 'package:noponto/features/updates/app_update_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeAppUpdateService extends AppUpdateService {
  _FakeAppUpdateService({
    this.currentVersion = '0.4.0',
    this.lastSeenVersion = '0.4.0',
    this.latestRelease,
  });

  final String currentVersion;
  String? lastSeenVersion;
  String? dismissedVersion;
  final ReleaseInfo? latestRelease;

  @override
  Future<String> getCurrentVersion() async => currentVersion;

  @override
  Future<ReleaseInfo?> fetchLatestRelease() async => latestRelease;

  @override
  Future<String?> getLastSeenVersion() async => lastSeenVersion;

  @override
  Future<void> setLastSeenVersion(String version) async {
    lastSeenVersion = version;
  }

  @override
  Future<String?> getDismissedUpdateVersion() async => dismissedVersion;

  @override
  Future<void> setDismissedUpdateVersion(String version) async {
    dismissedVersion = version;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PolylineInterpolator', () {
    test('interpolates smoothly at polyline midpoint with valid bearing', () {
      final interpolator = PolylineInterpolator([
        [-34.88120, -7.11501],
        [-34.87980, -7.11610],
      ]);

      expect(interpolator.totalLengthMeters, greaterThan(150));

      final mid = interpolator.sampleAtDistance(
        interpolator.totalLengthMeters / 2,
      );
      expect(mid.lat, closeTo(-7.115555, 0.0001));
      expect(mid.lng, closeTo(-34.88050, 0.0001));
      expect(mid.bearing, inInclusiveRange(0, 360));
    });

    test('slices a sub-polyline cleanly between two distances', () {
      final interpolator = PolylineInterpolator([
        [-34.8819, -7.1195],
        [-34.8719, -7.1195],
        [-34.8619, -7.1195],
      ]);

      final slice = interpolator.sliceBetween(300, 1400);
      expect(slice.length, greaterThanOrEqualTo(3));
      expect(slice.first[0], greaterThan(-34.8819));
      expect(slice.last[0], lessThan(-34.8619));

      final empty = interpolator.sliceBetween(1400, 300);
      expect(empty, isEmpty);
    });
  });

  group('FavoriteIconHelper', () {
    test('maps icon keys and legacy emojis to Material icons', () {
      expect(FavoriteIconHelper.resolveIcon('home'), Icons.home_rounded);
      expect(FavoriteIconHelper.resolveIcon('bus'), Icons.directions_bus_rounded);
      expect(FavoriteIconHelper.resolveIcon('\u{1F3E0}'), Icons.home_rounded);
      expect(FavoriteIconHelper.resolveIcon('\u{1F68C}'), Icons.directions_bus_rounded);
      expect(FavoriteIconHelper.resolveIcon('unknown'), Icons.place_rounded);
    });
  });

  group('FreshnessHelper', () {
    test('distinguishes live, crowd, delayed, scheduled and simulated feeds', () {
      final now = DateTime.utc(2026, 12, 1, 22, 0, 0);

      expect(
        FreshnessHelper.resolveLevel(
          now.subtract(const Duration(seconds: 6)),
          now,
        ),
        SignalFreshnessLevel.live,
      );
      expect(
        FreshnessHelper.formatLabel(
          now.subtract(const Duration(seconds: 6)),
          now,
        ),
        'Atualizado há 6s',
      );
      expect(
        FreshnessHelper.formatLabel(
          now.subtract(const Duration(seconds: 10)),
          now,
          source: 'crowd',
        ),
        'Comunitário · há 10s',
      );
      expect(
        FreshnessHelper.resolveLevel(
          now.subtract(const Duration(minutes: 3)),
          now,
        ),
        SignalFreshnessLevel.delayed,
      );
      expect(
        FreshnessHelper.formatLabel(
          now.subtract(const Duration(minutes: 3)),
          now,
        ),
        'Sem sinal há 3 min',
      );
      expect(
        FreshnessHelper.resolveLevel(null, now),
        SignalFreshnessLevel.scheduled,
      );
      expect(
        FreshnessHelper.formatLabel(null, now),
        'Previsto (tabela)',
      );
      expect(
        FreshnessHelper.resolveLevel(now, now, source: 'simulated'),
        SignalFreshnessLevel.simulated,
      );
      expect(
        FreshnessHelper.formatLabel(now, now, source: 'simulated'),
        'Simulação',
      );
      expect(FreshnessHelper.formatDurationMinutes(42), '42 min');
      expect(FreshnessHelper.formatDurationMinutes(60), '1h');
      expect(FreshnessHelper.formatDurationMinutes(75), '1h 15min');
      expect(FreshnessHelper.formatDurationMinutes(300), '5h');
      expect(FreshnessHelper.formatEtaMinutes(18000), '5h');
      expect(FreshnessHelper.formatEtaMinutes(null), 'Ver grade');
    });
  });

  group('AppUpdateService and AppChangelog', () {
    test('compares semantic versions accurately', () {
      expect(isNewerVersion('v0.4.0', '0.3.5'), isTrue);
      expect(isNewerVersion('v0.3.10', '0.3.5'), isTrue);
      expect(isNewerVersion('1.0.0', '0.9.9'), isTrue);
      expect(isNewerVersion('v0.4.0', '0.4.0+9'), isFalse);
      expect(isNewerVersion('v0.3.4', '0.3.5'), isFalse);
      expect(isNewerVersion('invalid', '0.4.0'), isFalse);
    });

    test('parses GitHub release payload and picks platform asset URL', () {
      final payload = {
        'tag_name': 'v0.4.4',
        'name': 'NoPonto v0.4.4',
        'body': '- Bug fixes\n- iOS support',
        'html_url': 'https://github.com/YanEmmanuel/NoPonto/releases/tag/v0.4.4',
        'assets': [
          {
            'name': 'checksums.txt',
            'browser_download_url': 'https://example.com/checksums.txt',
            'size': 256,
          },
          {
            'name': 'NoPonto-v0.4.4-android.apk',
            'browser_download_url':
                'https://github.com/YanEmmanuel/NoPonto/releases/download/v0.4.4/NoPonto-v0.4.4-android.apk',
            'size': 26214400,
          },
          {
            'name': 'NoPonto-v0.4.4-ios-unsigned.ipa',
            'browser_download_url':
                'https://github.com/YanEmmanuel/NoPonto/releases/download/v0.4.4/NoPonto-v0.4.4-ios-unsigned.ipa',
            'size': 31457280,
          },
        ],
      };

      final androidRelease = ReleaseInfo.fromGitHubJson(
        payload,
        platform: TargetPlatform.android,
      );
      expect(androidRelease.version, '0.4.4');
      expect(androidRelease.assetName, 'NoPonto-v0.4.4-android.apk');
      expect(androidRelease.downloadUrl, endsWith('.apk'));
      expect(androidRelease.formattedAssetSize, '25,0 MB');

      final iosRelease = ReleaseInfo.fromGitHubJson(
        payload,
        platform: TargetPlatform.iOS,
      );
      expect(iosRelease.version, '0.4.4');
      expect(iosRelease.assetName, 'NoPonto-v0.4.4-ios-unsigned.ipa');
      expect(iosRelease.downloadUrl, endsWith('.ipa'));
      expect(iosRelease.formattedAssetSize, '30,0 MB');
    });

    test('resolves bundled changelog entry for current version', () {
      final entry = AppChangelog.forVersion('v0.4.4+13');
      expect(entry.version, '0.4.4');
      expect(entry.features, isNotEmpty);
      expect(entry.fixes, isNotEmpty);
    });

    test('triggers changelog on version upgrade and detects remote update', () async {
      final fakeService = _FakeAppUpdateService(
        currentVersion: '0.4.0',
        lastSeenVersion: '0.3.5',
        latestRelease: const ReleaseInfo(
          tagName: 'v0.4.1',
          version: '0.4.1',
          title: 'NoPonto v0.4.1',
          body: '- New release',
          htmlUrl: 'https://github.com/YanEmmanuel/NoPonto/releases/tag/v0.4.1',
          downloadUrl:
              'https://github.com/YanEmmanuel/NoPonto/releases/download/v0.4.1/NoPonto-v0.4.1-android.apk',
        ),
      );
      final notifier = AppUpdateNotifier(fakeService);
      await notifier.initialize();

      expect(notifier.state.pendingChangelog, isNotNull);
      expect(notifier.state.pendingChangelog!.version, '0.4.0');
      expect(notifier.state.hasUpdate, isTrue);
      expect(notifier.state.shouldPromptUpdate, isTrue);

      await notifier.markChangelogSeen();
      expect(notifier.state.pendingChangelog, isNull);
      expect(fakeService.lastSeenVersion, '0.4.0');

      await notifier.dismissVersion('0.4.1');
      expect(notifier.state.shouldPromptUpdate, isFalse);
      expect(fakeService.dismissedVersion, '0.4.1');
    });
  });

  group('LiveVehicleMotionEngine', () {
    final interpolator = PolylineInterpolator([
      [-34.8819, -7.1195],
      [-34.8619, -7.1195],
    ]);

    test('glides live official bus smoothly between GPS updates without freezing', () {
      final engine = LiveVehicleMotionEngine();
      final baseTime = DateTime.utc(2026, 12, 2, 20, 0, 0);
      final baseMs = baseTime.millisecondsSinceEpoch;

      engine.syncVehicles(
        vehicles: [
          LiveVehicle(
            vehiclePrefix: '0812',
            routeCode: 'SAO0510',
            lat: -7.1195,
            lng: -34.8790,
            bearing: 90,
            speedKmh: 21.6,
            direction: 'outbound',
            distMeters: 300,
            shapeProgress: 0.15,
            lastSeenAt: baseTime,
            lastMovedAt: baseTime,
            freshness: 'live',
            source: 'official',
          ),
        ],
        pollingIntervalMs: 10000,
        nowMs: baseMs,
      );

      double prevDist = 300;
      for (var stepIdx = 1; stepIdx <= 80; stepIdx++) {
        final poses = engine.step(
          nowMs: baseMs + stepIdx * 100,
          interpolator: interpolator,
        );
        final dist = poses['0812']!.distMeters;
        expect(dist, greaterThanOrEqualTo(prevDist));
        prevDist = dist;
      }

      expect(prevDist, greaterThan(335));
      expect(prevDist, lessThanOrEqualTo(300 + LiveVehicleMotionEngine.maxLeadMeters));
    });

    test('never teleports backward on minor overshoot and keeps parked bus stationary', () {
      final engine = LiveVehicleMotionEngine();
      final baseTime = DateTime.utc(2026, 12, 2, 20, 0, 0);
      final baseMs = baseTime.millisecondsSinceEpoch;

      engine.syncVehicles(
        vehicles: [
          LiveVehicle(
            vehiclePrefix: 'MOVING',
            routeCode: 'SAO0510',
            lat: -7.1195,
            lng: -34.8790,
            bearing: 90,
            speedKmh: 25,
            direction: 'outbound',
            distMeters: 400,
            shapeProgress: 0.2,
            lastSeenAt: baseTime,
            lastMovedAt: baseTime,
            freshness: 'live',
            source: 'official',
          ),
          LiveVehicle(
            vehiclePrefix: 'PARKED',
            routeCode: 'SAO0510',
            lat: -7.1195,
            lng: -34.8750,
            bearing: 90,
            speedKmh: 0,
            direction: 'outbound',
            distMeters: 800,
            shapeProgress: 0.4,
            lastSeenAt: baseTime,
            lastMovedAt: baseTime.subtract(const Duration(seconds: 90)),
            freshness: 'live',
            source: 'official',
          ),
        ],
        pollingIntervalMs: 10000,
        nowMs: baseMs,
      );

      for (var i = 1; i <= 50; i++) {
        engine.step(nowMs: baseMs + i * 100, interpolator: interpolator);
      }

      final movingBefore = engine.trackFor('MOVING')!.currentDistMeters;
      final parkedAfter = engine.trackFor('PARKED')!.currentDistMeters;
      expect(parkedAfter, closeTo(800, 0.5));
      expect(movingBefore, greaterThan(425));

      final t5 = baseTime.add(const Duration(seconds: 5));
      engine.syncVehicles(
        vehicles: [
          LiveVehicle(
            vehiclePrefix: 'MOVING',
            routeCode: 'SAO0510',
            lat: -7.1195,
            lng: -34.8788,
            bearing: 90,
            speedKmh: 10,
            direction: 'outbound',
            distMeters: movingBefore - 20,
            shapeProgress: 0.21,
            lastSeenAt: t5,
            lastMovedAt: t5,
            freshness: 'live',
            source: 'official',
          ),
        ],
        pollingIntervalMs: 10000,
        nowMs: t5.millisecondsSinceEpoch,
      );

      final posesAfter = engine.step(
        nowMs: t5.millisecondsSinceEpoch + 100,
        interpolator: interpolator,
      );
      expect(posesAfter['MOVING']!.distMeters, greaterThanOrEqualTo(movingBefore));
    });
  });

  group('ApproachingBusEvaluator', () {
    const boardStop = RouteStopPoint(
      code: 'PARADA#1582',
      name: 'P1582',
      nickname: 'Parada Lagoa',
      address: 'Av. Epitácio Pessoa',
      lat: -7.1195,
      lng: -34.8819,
      distanceMeters: 2000,
    );

    const transitLeg = RouteLeg(
      mode: 'TRANSIT',
      distanceMeters: 4500,
      durationSeconds: 900,
      polyline: [
        [-34.8819, -7.1195],
        [-34.8451, -7.0989],
      ],
      routeCode: 'SAO0510',
      shortNumber: '510',
      routeName: 'TAMBAÚ',
      direction: 'outbound',
      boardStop: boardStop,
      vehiclePrefix: '0812',
    );

    LiveVehicle makeBus({
      required String prefix,
      required double distMeters,
      int? etaSeconds,
      int? remainingMeters,
    }) {
      final now = DateTime.now();
      return LiveVehicle(
        vehiclePrefix: prefix,
        routeCode: 'SAO0510',
        lat: -7.1210,
        lng: -34.8830,
        bearing: 45,
        speedKmh: 25,
        direction: 'outbound',
        distMeters: distMeters,
        shapeProgress: 0.2,
        lastSeenAt: now,
        lastMovedAt: now,
        freshness: 'live',
        source: 'official',
        nextStopEtas: etaSeconds != null && remainingMeters != null
            ? [
                VehicleStopEtaModel(
                  stopCode: 'PARADA#1582',
                  distanceMeters: 2000,
                  remainingMeters: remainingMeters,
                  etaSeconds: etaSeconds,
                ),
              ]
            : const [],
      );
    }

    test('resolves searching, enRoute, approaching, arrived and skipped bus', () {
      final empty = ApproachingBusEvaluator.evaluate(
        leg: transitLeg,
        liveVehicles: const [],
      );
      expect(empty.stage, BusApproachStage.searching);

      final enRoute = ApproachingBusEvaluator.evaluate(
        leg: transitLeg,
        liveVehicles: [
          makeBus(
            prefix: '0812',
            distMeters: 600,
            remainingMeters: 1400,
            etaSeconds: 240,
          ),
        ],
      );
      expect(enRoute.stage, BusApproachStage.enRoute);
      expect(enRoute.vehicle?.vehiclePrefix, '0812');
      expect(enRoute.stopsAway, 4);

      final approaching = ApproachingBusEvaluator.evaluate(
        leg: transitLeg,
        liveVehicles: [
          makeBus(
            prefix: '0812',
            distMeters: 1650,
            remainingMeters: 350,
            etaSeconds: 75,
          ),
        ],
      );
      expect(approaching.stage, BusApproachStage.approaching);

      final arrived = ApproachingBusEvaluator.evaluate(
        leg: transitLeg,
        liveVehicles: [
          makeBus(
            prefix: '0812',
            distMeters: 1930,
            remainingMeters: 70,
            etaSeconds: 18,
          ),
          makeBus(
            prefix: '0955',
            distMeters: 1100,
            remainingMeters: 900,
            etaSeconds: 180,
          ),
        ],
      );
      expect(arrived.stage, BusApproachStage.arrived);
      expect(arrived.vehicle?.vehiclePrefix, '0812');

      final afterSkip = ApproachingBusEvaluator.evaluate(
        leg: transitLeg,
        liveVehicles: [
          makeBus(
            prefix: '0812',
            distMeters: 1930,
            remainingMeters: 70,
            etaSeconds: 18,
          ),
          makeBus(
            prefix: '0955',
            distMeters: 1100,
            remainingMeters: 900,
            etaSeconds: 180,
          ),
        ],
        ignoredVehiclePrefixes: const {'0812'},
      );
      expect(afterSkip.stage, BusApproachStage.enRoute);
      expect(afterSkip.vehicle?.vehiclePrefix, '0955');
    });
  });

  group('Trip Mode: Alighting Alarm and Integration Timer', () {
    test('triggers according to configured stop threshold and never twice', () {
      expect(
        shouldTriggerAlightingAlarm(
          stopsRemaining: 5,
          remainingMeters: 1200,
          alreadyTriggered: false,
        ),
        isFalse,
      );
      expect(
        shouldTriggerAlightingAlarm(
          stopsRemaining: 2,
          remainingMeters: 900,
          alreadyTriggered: false,
        ),
        isTrue,
      );
      expect(
        shouldTriggerAlightingAlarm(
          stopsRemaining: 4,
          remainingMeters: 380,
          alreadyTriggered: false,
        ),
        isTrue,
      );
      expect(
        shouldTriggerAlightingAlarm(
          stopsRemaining: 3,
          remainingMeters: 900,
          alreadyTriggered: false,
          stopThreshold: 3,
        ),
        isTrue,
      );
      expect(
        shouldTriggerAlightingAlarm(
          stopsRemaining: 2,
          remainingMeters: 350,
          alreadyTriggered: false,
          stopThreshold: 1,
        ),
        isFalse,
      );
      expect(
        shouldTriggerAlightingAlarm(
          stopsRemaining: 1,
          remainingMeters: 120,
          alreadyTriggered: true,
        ),
        isFalse,
      );
    });

    test('persists integration countdown across SQLite serialization', () async {
      final db = LocalSqliteDatabase(customPath: inMemoryDatabasePath);
      final boarded = DateTime.utc(2026, 12, 1, 21, 0, 0);
      final trip = ActiveTripState(
        routeCode: 'SAO0120',
        routeShortNumber: '120',
        routeName: 'PARQUE DO SOL',
        vehiclePrefix: 'SIM01',
        destinationStopCode: 'PARADA#1582',
        destinationStopName: 'Parada P1582',
        destinationDistanceMeters: 10099.2,
        boardedAt: boarded,
        integrationMinutes: 120,
        integrationCardName: 'Passe Legal',
      );

      await db.saveActiveTrip(trip.toSqliteRow());
      final loadedRow = await db.loadActiveTrip();
      expect(loadedRow, isNotNull);

      final restored = ActiveTripState.fromSqliteRow(loadedRow!);
      expect(restored.routeCode, 'SAO0120');
      expect(
        restored.remainingIntegration(boarded.add(const Duration(minutes: 45))),
        const Duration(minutes: 75),
      );

      await db.clearActiveTrip();
      expect(await db.loadActiveTrip(), isNull);
      await db.close();
    });
  });

  group('Offline SQLite: Favorites and Stop Code Search', () {
    test('handles favorites CRUD and offline search by stop code P1582', () async {
      final db = LocalSqliteDatabase(customPath: inMemoryDatabasePath);

      await db.saveBundle(
        SyncBundle(
          version: 'vtest',
          city: 'jpa',
          generatedAt: DateTime.utc(2026, 12, 1),
          stops: const [
            TransitStop(
              code: 'PARADA#1582',
              name: 'P1582',
              nickname: 'Parada P1582',
              address: 'R. Inácio Albino Neto - Gramame',
              lat: -7.19142,
              lng: -34.870601,
            ),
          ],
          routes: const [
            TransitRouteSummary(
              code: 'SAO0120',
              shortNumber: '120',
              name: 'PARQUE DO SOL',
              terminalName: 'Terminal Parque do Sol',
              outboundLabel: 'Parque da Lagoa',
              inboundLabel: 'Terminal Parque do Sol',
              polylineCoordinates: [
                [-34.8706, -7.1914],
                [-34.8819, -7.1194],
              ],
            ),
          ],
          routeStops: const [],
          schedules: const [],
        ),
      );

      final foundStops = await db.searchStopsOffline('P1582');
      expect(foundStops.length, 1);
      expect(foundStops.first.code, 'PARADA#1582');

      final offlineRoute = await db.getRouteDetailsOffline('SAO0120');
      expect(offlineRoute, isNotNull);
      expect(offlineRoute!.polylineCoordinates.length, 2);
      expect(offlineRoute.summary.outboundLabel, 'Parque da Lagoa');

      await db.upsertFavorite(
        const FavoriteItem(
          kind: FavoriteKind.stop,
          refCode: 'PARADA#1582',
          label: 'Ponto de Casa',
          emoji: 'home',
          sortOrder: 0,
        ),
      );
      await db.upsertFavorite(
        const FavoriteItem(
          kind: FavoriteKind.route,
          refCode: 'SAO0120',
          label: 'Linha 120',
          emoji: 'bus',
          sortOrder: 1,
        ),
      );

      final favs = await db.getFavorites();
      expect(favs.length, 2);
      expect(favs.first.label, 'Ponto de Casa');

      await db.deleteFavorite(FavoriteKind.stop, 'PARADA#1582');
      expect((await db.getFavorites()).length, 1);

      await db.close();
    });
  });

  group('FastStopClusterer', () {
    test('clusters nearby stops at low zoom and expands at high zoom', () {
      final stops = List.generate(
        60,
        (i) => TransitStop(
          code: 'PARADA#$i',
          name: 'P$i',
          nickname: 'Parada P$i',
          address: 'Av. Epitácio Pessoa, $i',
          lat: -7.1195 + (i < 50 ? i * 0.00005 : i * 0.003),
          lng: -34.8450 + (i < 50 ? i * 0.00005 : i * 0.003),
        ),
      );

      final clustered = FastStopClusterer.cluster(
        stops: stops,
        zoom: 13.5,
        maxVisibleItems: 48,
      );
      expect(clustered.length, lessThan(stops.length));
      expect(clustered.any((c) => c.isCluster), isTrue);

      final expanded = FastStopClusterer.cluster(
        stops: stops,
        zoom: 16.0,
        maxVisibleItems: 20,
      );
      expect(expanded.length, 20);
      expect(expanded.every((c) => !c.isCluster), isTrue);
    });
  });

  group('Mobile Boot (390x844) and SQLite Concurrency', () {
    test('concurrent LocalSqliteDatabase access does not fail', () async {
      final db = LocalSqliteDatabase(customPath: inMemoryDatabasePath);
      final results = await Future.wait([
        db.getFavorites(),
        db.loadActiveTrip(),
        db.getSyncedVersion(),
        db.queryNearbyStopsOffline(lat: -7.1195, lng: -34.8819),
      ]);
      expect(results.length, 4);
      await db.close();
    });

    testWidgets('NoPontoApp boots cleanly on mobile viewport and opens sheets',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final testDb = LocalSqliteDatabase(customPath: inMemoryDatabasePath);
      addTearDown(testDb.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDbProvider.overrideWithValue(testDb),
            appUpdateServiceProvider.overrideWithValue(_FakeAppUpdateService()),
          ],
          child: const NoPontoApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('Para onde vamos?'), findsOneWidget);

      await tester.tap(find.byTooltip('Configurações e sobre'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Versão v0.4.0'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('Para onde vamos?').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.takeException(), isNull);
      expect(find.text('Para onde vamos?'), findsWidgets);
    });

    testWidgets('shows changelog modal after upgrade and update modal for newer GitHub release',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final testDb = LocalSqliteDatabase(customPath: inMemoryDatabasePath);
      addTearDown(testDb.close);

      final fakeUpdater = _FakeAppUpdateService(
        currentVersion: '0.4.0',
        lastSeenVersion: '0.3.5',
        latestRelease: const ReleaseInfo(
          tagName: 'v0.4.1',
          version: '0.4.1',
          title: 'NoPonto v0.4.1',
          body: '- Better live tracking\n- Stability fixes',
          htmlUrl: 'https://github.com/YanEmmanuel/NoPonto/releases/tag/v0.4.1',
          downloadUrl:
              'https://github.com/YanEmmanuel/NoPonto/releases/download/v0.4.1/NoPonto-v0.4.1-android.apk',
          assetName: 'NoPonto-v0.4.1-android.apk',
          assetSizeBytes: 25165824,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDbProvider.overrideWithValue(testDb),
            appUpdateServiceProvider.overrideWithValue(fakeUpdater),
          ],
          child: const NoPontoApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('NoPonto atualizado!'), findsOneWidget);
      expect(find.text('Entendi, vamos lá!'), findsOneWidget);

      await tester.tap(find.text('Entendi, vamos lá!'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull);
      expect(find.text('Nova versão disponível!'), findsOneWidget);
      expect(find.text('Baixar nova versão'), findsOneWidget);
    });

    testWidgets('GuidedNavigationOverlay shows Uber-style bus arrival and confirms boarding',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      const boardStop = RouteStopPoint(
        code: 'PARADA#1582',
        name: 'P1582',
        nickname: 'Parada Lagoa',
        address: 'Av. Epitácio Pessoa',
        lat: -7.1195,
        lng: -34.8819,
        distanceMeters: 2000,
      );
      const alightStop = RouteStopPoint(
        code: 'PARADA#2010',
        name: 'P2010',
        nickname: 'Manaíra Shopping',
        address: 'Av. Flávio Ribeiro Coutinho',
        lat: -7.0989,
        lng: -34.8451,
        distanceMeters: 6500,
      );
      final itinerary = PlannedItinerary(
        id: 'it-1',
        categories: const ['FASTEST'],
        primaryCategory: 'FASTEST',
        totalDurationMinutes: 20,
        totalDurationSeconds: 1200,
        walkingMeters: 120,
        totalFareType: 'SINGLE',
        integrationMinutes: 120,
        integrationCardName: 'Passe Legal',
        reliabilityBadge: 'LIVE_GPS',
        estimatedDepartureTime: now,
        estimatedArrivalTime: now.add(const Duration(minutes: 20)),
        leaveHomeInMinutes: 0,
        leaveHomeInstruction: 'Saia agora',
        transfersCount: 0,
        legs: [
          RouteLeg(
            mode: 'TRANSIT',
            distanceMeters: 4500,
            durationSeconds: 900,
            polyline: const [
              [-34.8819, -7.1195],
              [-34.8451, -7.0989],
            ],
            routeCode: 'SAO0510',
            shortNumber: '510',
            routeName: 'TAMBAÚ',
            direction: 'outbound',
            boardStop: boardStop,
            alightStop: alightStop,
            stopsCount: 10,
            vehiclePrefix: '0812',
            isLive: true,
            estimatedBoardTime: now,
            estimatedAlightTime: now.add(const Duration(minutes: 15)),
          ),
        ],
      );

      final arrivedBus = LiveVehicle(
        vehiclePrefix: '0812',
        routeCode: 'SAO0510',
        lat: -7.1196,
        lng: -34.8820,
        bearing: 45,
        speedKmh: 12,
        direction: 'outbound',
        distMeters: 1940,
        shapeProgress: 0.3,
        lastSeenAt: now,
        lastMovedAt: now,
        freshness: 'live',
        source: 'official',
        nextStopEtas: const [
          VehicleStopEtaModel(
            stopCode: 'PARADA#1582',
            distanceMeters: 2000,
            remainingMeters: 60,
            etaSeconds: 15,
          ),
        ],
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final routingNotifier = container.read(routingProvider.notifier);
      routingNotifier.state = RoutingUiState(
        plan: RoutePlanResponse(
          originLat: -7.1195,
          originLng: -34.8819,
          originLabel: 'Lagoa',
          destLat: -7.0989,
          destLng: -34.8451,
          destLabel: 'Manaíra Shopping',
          requestedDepartureTime: now,
          itineraries: [itinerary],
        ),
        isNavigating: true,
        activeLegIndex: 0,
        transitLegPhase: TransitLegPhase.waitingAtStop,
        approachingBus: ApproachingBusSnapshot(
          stage: BusApproachStage.arrived,
          vehicle: arrivedBus,
          remainingMeters: 60,
          etaSeconds: 15,
          stopsAway: 0,
          progress: 1.0,
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: GuidedNavigationOverlay(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Ônibus chegou na parada!'), findsOneWidget);
      expect(find.text('Sim, começar embarque'), findsOneWidget);

      await tester.tap(find.text('Sim, começar embarque'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(container.read(routingProvider).isOnBoardGuidedBus, isTrue);
      expect(find.text('Cheguei ao destino'), findsOneWidget);
    });
  });
}
