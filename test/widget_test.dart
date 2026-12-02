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
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PolylineInterpolator', () {
    test('interpola suavemente no ponto médio da polilinha com bearing válido', () {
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

  group('FreshnessHelper (Anti-Fantasmas)', () {
    test('diferencia live, comunitário, sem sinal, tabela e simulação', () {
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
      // Simulado nunca se disfarça de live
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

  group('Modo Viagem: Alarme de Desembarque & Integração', () {
    test('dispara em <= 2 paradas OU <= 400m e nunca dispara duas vezes', () {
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
          stopsRemaining: 1,
          remainingMeters: 120,
          alreadyTriggered: true,
        ),
        isFalse,
      );
    });

    test('cronômetro de integração sobrevive a serialização no SQLite', () async {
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

  group('SQLite Offline: Favoritos e busca por código de parada', () {
    test('CRUD de favoritos e busca offline por código P1582', () async {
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

  group('FastStopClusterer (Performance O(N))', () {
    test('agrupa paradas próximas em zoom baixo e expande em zoom alto respeitando limite', () {
      final stops = List.generate(
        60,
        (i) => TransitStop(
          code: 'PARADA#$i',
          name: 'P$i',
          nickname: 'Parada P$i',
          address: 'Av. Epitácio Pessoa, $i',
          // 50 paradas bem próximas + 10 mais afastadas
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

  group('Boot Completo Mobile (390x844) + Concorrência SQLite', () {
    test('abertura concorrente do LocalSqliteDatabase não falha com table already exists', () async {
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

    testWidgets('NoPontoApp abre em tela de celular (390x844) sem erros ou crashes', (tester) async {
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
          ],
          child: const NoPontoApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('🧭 Para onde vamos?'), findsOneWidget);

      // Testa abrir a tela "Para onde vamos?" sem crash de Riverpod
      await tester.tap(find.text('🧭 Para onde vamos?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.takeException(), isNull);
      expect(find.text('Para onde vamos?'), findsOneWidget);
    });
  });
}
