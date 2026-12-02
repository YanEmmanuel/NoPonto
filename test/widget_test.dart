import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:noponto/app.dart';
import 'package:noponto/core/utils/fast_stop_clusterer.dart';
import 'package:noponto/core/utils/freshness_helper.dart';
import 'package:noponto/core/utils/polyline_interpolator.dart';
import 'package:noponto/data/local/local_sqlite_database.dart';
import 'package:noponto/data/models/favorite_item.dart';
import 'package:noponto/data/models/sync_bundle.dart';
import 'package:noponto/data/models/transit_route.dart';
import 'package:noponto/data/models/transit_stop.dart';
import 'package:noponto/features/map/providers/app_providers.dart';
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

    test('parses GitHub release payload and picks APK download URL', () {
      final release = ReleaseInfo.fromGitHubJson({
        'tag_name': 'v0.4.1',
        'name': 'NoPonto v0.4.1',
        'body': '- Bug fixes\n- Faster map',
        'html_url': 'https://github.com/YanEmmanuel/NoPonto/releases/tag/v0.4.1',
        'assets': [
          {
            'name': 'checksums.txt',
            'browser_download_url': 'https://example.com/checksums.txt',
            'size': 256,
          },
          {
            'name': 'NoPonto-v0.4.1-android.apk',
            'browser_download_url':
                'https://github.com/YanEmmanuel/NoPonto/releases/download/v0.4.1/NoPonto-v0.4.1-android.apk',
            'size': 26214400,
          },
        ],
      });

      expect(release.version, '0.4.1');
      expect(release.assetName, 'NoPonto-v0.4.1-android.apk');
      expect(release.downloadUrl, endsWith('.apk'));
      expect(release.formattedAssetSize, '25,0 MB');
    });

    test('resolves bundled changelog entry for current version', () {
      final entry = AppChangelog.forVersion('v0.4.0+9');
      expect(entry.version, '0.4.0');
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
          emoji: '🏠',
          sortOrder: 0,
        ),
      );
      await db.upsertFavorite(
        const FavoriteItem(
          kind: FavoriteKind.route,
          refCode: 'SAO0120',
          label: 'Linha 120',
          emoji: '🚌',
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
      expect(find.text('🧭 Para onde vamos?'), findsOneWidget);

      await tester.tap(find.byTooltip('Configurações e sobre'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Versão v0.4.0'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('🧭 Para onde vamos?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.takeException(), isNull);
      expect(find.text('Para onde vamos?'), findsOneWidget);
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
  });
}
