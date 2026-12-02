import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/utils/polyline_interpolator.dart';
import '../models/favorite_item.dart';
import '../models/sync_bundle.dart';
import '../models/transit_route.dart';
import '../models/transit_stop.dart';

/// Banco local SQLite (v2) para abertura instantânea, radar de paradas por viewport,
/// favoritos locais, cronômetro de integração persistido e modo 100% offline.
class LocalSqliteDatabase {
  LocalSqliteDatabase({String? customPath}) : _customPath = customPath;

  final String? _customPath;
  Database? _db;
  Future<Database>? _openingFuture;

  /// Singleton assíncrono com trava contra abertura concorrente (evita `table already exists`
  /// e `SQLITE_BUSY` quando vários providers acessam o banco no primeiro boot do Android).
  Future<Database> get database {
    if (_db != null && _db!.isOpen) return Future.value(_db!);
    return _openingFuture ??= _openDatabaseSafely();
  }

  Future<Database> _openDatabaseSafely() async {
    try {
      final dbPath =
          _customPath ?? p.join(await getDatabasesPath(), 'noponto_cache.db');
      final opened = await openDatabase(
        dbPath,
        version: 2,
        onCreate: (db, version) async {
          await _createV1Tables(db);
          await _upgradeV1ToV2(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await _upgradeV1ToV2(db);
          }
        },
      );
      _db = opened;
      return opened;
    } catch (e) {
      _openingFuture = null;
      rethrow;
    }
  }

  Future<void> close() async {
    _openingFuture = null;
    await _db?.close();
    _db = null;
  }

  Future<void> _createV1Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stops (
        code TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        nickname TEXT,
        address TEXT NOT NULL,
        lat REAL NOT NULL,
        lng REAL NOT NULL
      );
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_local_stops_lat_lng ON stops (lat, lng);');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS routes (
        code TEXT PRIMARY KEY,
        short_number TEXT NOT NULL,
        name TEXT NOT NULL,
        terminal_name TEXT NOT NULL,
        total_length_meters REAL NOT NULL DEFAULT 0,
        turnaround_distance_meters REAL NOT NULL DEFAULT 0
      );
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_local_routes_short ON routes (short_number);');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS route_stops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route_code TEXT NOT NULL,
        stop_code TEXT NOT NULL,
        stop_sequence INTEGER NOT NULL,
        distance_meters REAL NOT NULL,
        direction TEXT NOT NULL
      );
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_local_rs_route ON route_stops (route_code, distance_meters);');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_local_rs_stop ON route_stops (stop_code);');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS route_schedules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route_code TEXT NOT NULL,
        company TEXT NOT NULL,
        departure_time TEXT NOT NULL
      );
    ''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_local_sched_route ON route_schedules (route_code, departure_time);');
  }

  Future<void> _upgradeV1ToV2(Database db) async {
    Future<void> safeAlter(String sql) async {
      try {
        await db.execute(sql);
      } catch (_) {
        // coluna já existe
      }
    }

    await safeAlter('ALTER TABLE routes ADD COLUMN outbound_label TEXT;');
    await safeAlter('ALTER TABLE routes ADD COLUMN inbound_label TEXT;');
    await safeAlter('ALTER TABLE routes ADD COLUMN color TEXT;');
    await safeAlter('ALTER TABLE routes ADD COLUMN polyline_json TEXT;');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS favorites (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL CHECK (kind IN ('stop','route')),
        ref_code TEXT NOT NULL,
        label TEXT NOT NULL,
        emoji TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        UNIQUE (kind, ref_code)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS active_trip (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        route_code TEXT NOT NULL,
        route_short_number TEXT NOT NULL,
        route_name TEXT NOT NULL,
        vehicle_prefix TEXT NOT NULL,
        destination_stop_code TEXT NOT NULL,
        destination_stop_name TEXT NOT NULL,
        destination_distance_meters REAL NOT NULL,
        boarded_at TEXT NOT NULL,
        integration_minutes INTEGER NOT NULL DEFAULT 120,
        alarm_triggered INTEGER NOT NULL DEFAULT 0
      );
    ''');
  }

  Future<String?> getSyncedVersion() async {
    final db = await database;
    final rows = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: ['bundle_version'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> saveBundle(SyncBundle bundle) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('route_schedules');
      await txn.delete('route_stops');
      await txn.delete('routes');
      await txn.delete('stops');

      final batch = txn.batch();

      for (final stop in bundle.stops) {
        batch.insert(
          'stops',
          stop.toSqliteRow(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final route in bundle.routes) {
        batch.insert(
          'routes',
          route.toSqliteRow(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final rs in bundle.routeStops) {
        batch.insert('route_stops', rs.toSqliteRow());
      }

      for (final sc in bundle.schedules) {
        batch.insert('route_schedules', sc.toSqliteRow());
      }

      batch.insert(
        'sync_meta',
        {'key': 'bundle_version', 'value': bundle.version},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      batch.insert(
        'sync_meta',
        {'key': 'synced_at', 'value': DateTime.now().toIso8601String()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await batch.commit(noResult: true);
    });
  }

  /// Radar de paradas por bounding box da viewport atual (100% offline, < 10ms).
  Future<List<TransitStop>> queryStopsInBounds({
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
    int limit = 400,
  }) async {
    final db = await database;
    final rows = await db.query(
      'stops',
      where: 'lat BETWEEN ? AND ? AND lng BETWEEN ? AND ?',
      whereArgs: [minLat, maxLat, minLng, maxLng],
      limit: limit,
    );
    return rows.map((r) => TransitStop.fromSqliteRow(r)).toList();
  }

  Future<TransitStop?> getStopByCodeOffline(String stopCode) async {
    final db = await database;
    final rows = await db.query(
      'stops',
      where: 'code = ?',
      whereArgs: [stopCode],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final now = DateTime.now();
    final arrivals = await _loadStopRoutesOffline(db, stopCode, now);
    return TransitStop.fromSqliteRow(rows.first, routes: arrivals);
  }

  Future<List<TransitStop>> queryNearbyStopsOffline({
    required double lat,
    required double lng,
    double radiusMeters = 500,
  }) async {
    final db = await database;
    final latDelta = radiusMeters / 111320.0;
    final lngDelta =
        radiusMeters / (111320.0 * math.max(0.1, math.cos(lat * math.pi / 180)));

    final stopRows = await db.query(
      'stops',
      where: 'lat BETWEEN ? AND ? AND lng BETWEEN ? AND ?',
      whereArgs: [
        lat - latDelta,
        lat + latDelta,
        lng - lngDelta,
        lng + lngDelta,
      ],
    );

    final withDistance = <(Map<String, Object?> row, double dist)>[];
    for (final row in stopRows) {
      final d = PolylineInterpolator.haversineMeters(
        lat,
        lng,
        (row['lat'] as num).toDouble(),
        (row['lng'] as num).toDouble(),
      );
      if (d <= radiusMeters) {
        withDistance.add((row, d));
      }
    }
    withDistance.sort((a, b) => a.$2.compareTo(b.$2));
    final topStops = withDistance.take(20).toList();
    if (topStops.isEmpty) return const [];

    final now = DateTime.now();
    final results = <TransitStop>[];

    for (final (row, dist) in topStops) {
      final stopCode = row['code'] as String;
      final arrivals = await _loadStopRoutesOffline(db, stopCode, now);
      results.add(
        TransitStop.fromSqliteRow(
          row,
          walkingDistanceMeters: dist,
          routes: arrivals,
        ),
      );
    }

    return results;
  }

  Future<List<StopRouteArrival>> _loadStopRoutesOffline(
    Database db,
    String stopCode,
    DateTime now,
  ) async {
    final routeRows = await db.rawQuery('''
      SELECT
        rs.route_code,
        r.short_number,
        r.name,
        r.terminal_name,
        r.outbound_label,
        r.inbound_label,
        rs.direction,
        rs.distance_meters
      FROM route_stops rs
      INNER JOIN routes r ON r.code = rs.route_code
      WHERE rs.stop_code = ?
      GROUP BY rs.route_code, rs.direction
      ORDER BY r.short_number ASC
    ''', [stopCode]);

    final arrivals = <StopRouteArrival>[];
    for (final rr in routeRows) {
      final routeCode = rr['route_code'] as String;
      final direction = rr['direction'] as String;
      final dirLabel = direction == 'outbound'
          ? rr['outbound_label'] as String?
          : rr['inbound_label'] as String?;
      final distM = (rr['distance_meters'] as num).toDouble();
      final nextSched = await _findNextScheduledArrival(db, routeCode, distM, now);
      arrivals.add(
        StopRouteArrival(
          routeCode: routeCode,
          shortNumber: rr['short_number'] as String,
          routeName: rr['name'] as String,
          terminalName: rr['terminal_name'] as String,
          direction: direction,
          directionLabel: dirLabel != null ? '→ $dirLabel' : null,
          stopDistanceMeters: distM,
          scheduledDepartureTime: nextSched,
        ),
      );
    }
    return arrivals;
  }

  Future<DateTime?> _findNextScheduledArrival(
    Database db,
    String routeCode,
    double stopDistanceMeters,
    DateTime now,
  ) async {
    final offsetSec = (stopDistanceMeters / (18 / 3.6)).round();
    final minDep = now.subtract(Duration(seconds: offsetSec));
    final rows = await db.query(
      'route_schedules',
      columns: ['departure_time'],
      where: 'route_code = ? AND departure_time >= ?',
      whereArgs: [routeCode, minDep.toUtc().toIso8601String()],
      orderBy: 'departure_time ASC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final dep = DateTime.tryParse(rows.first['departure_time'] as String);
    return dep?.add(Duration(seconds: offsetSec));
  }

  Future<List<TransitRouteSummary>> searchRoutesOffline(String query) async {
    final db = await database;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      final rows = await db.query(
        'routes',
        orderBy: 'short_number ASC',
        limit: 40,
      );
      return rows.map(TransitRouteSummary.fromSqliteRow).toList();
    }

    final like = '%$trimmed%';
    final rows = await db.query(
      'routes',
      where:
          'short_number LIKE ? OR name LIKE ? OR terminal_name LIKE ? OR outbound_label LIKE ? OR inbound_label LIKE ? OR code LIKE ?',
      whereArgs: ['$trimmed%', like, like, like, like, like],
      orderBy: 'short_number ASC',
      limit: 30,
    );
    return rows.map(TransitRouteSummary.fromSqliteRow).toList();
  }

  /// Pesquisa offline de paradas aceitando código (`P1582` / `PARADA#1582`), nome, apelido ou endereço.
  Future<List<TransitStop>> searchStopsOffline(String query) async {
    final db = await database;
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final codeMatch = RegExp(r'^(?:p|parada#?)\s*(\d+)$', caseSensitive: false)
        .firstMatch(trimmed);
    final exactCode = codeMatch != null ? 'PARADA#${codeMatch.group(1)}' : '';
    final like = '%$trimmed%';

    final rows = await db.rawQuery(
      '''
      SELECT * FROM stops
      WHERE code = ? OR nickname LIKE ? OR name LIKE ? OR address LIKE ?
      ORDER BY CASE WHEN code = ? THEN 0 ELSE 1 END, name ASC
      LIMIT 25
      ''',
      [exactCode, like, like, like, exactCode],
    );
    return rows.map((r) => TransitStop.fromSqliteRow(r)).toList();
  }

  Future<TransitRouteDetails?> getRouteDetailsOffline(String routeCode) async {
    final db = await database;
    final routeRows = await db.query(
      'routes',
      where: 'code = ? OR short_number = ?',
      whereArgs: [routeCode, routeCode],
      limit: 1,
    );
    if (routeRows.isEmpty) return null;

    final summary = TransitRouteSummary.fromSqliteRow(routeRows.first);

    final stopRows = await db.rawQuery('''
      SELECT
        rs.stop_code,
        rs.stop_sequence,
        rs.distance_meters,
        rs.direction,
        s.name,
        s.nickname,
        s.address,
        s.lat,
        s.lng
      FROM route_stops rs
      INNER JOIN stops s ON s.code = rs.stop_code
      WHERE rs.route_code = ?
      ORDER BY rs.distance_meters ASC
    ''', [summary.code]);

    final schedRows = await db.query(
      'route_schedules',
      where: 'route_code = ?',
      whereArgs: [summary.code],
      orderBy: 'departure_time ASC',
    );

    final orderedStops = stopRows
        .map(
          (r) => OrderedRouteStop(
            code: r['stop_code'] as String,
            stopSequence: (r['stop_sequence'] as num).toInt(),
            distanceMeters: (r['distance_meters'] as num).toDouble(),
            direction: r['direction'] as String,
            name: r['name'] as String,
            nickname: r['nickname'] as String?,
            address: r['address'] as String,
            lat: (r['lat'] as num).toDouble(),
            lng: (r['lng'] as num).toDouble(),
          ),
        )
        .toList();

    final schedules = schedRows
        .map(
          (s) => RouteScheduleEntry(
            company: s['company'] as String,
            departureTime: DateTime.parse(s['departure_time'] as String),
          ),
        )
        .toList();

    final coords = summary.polylineCoordinates.length >= 2
        ? summary.polylineCoordinates
        : orderedStops.map((s) => <double>[s.lng, s.lat]).toList();

    return TransitRouteDetails(
      summary: summary,
      polylineCoordinates: coords,
      stops: orderedStops,
      schedules: schedules,
    );
  }

  // ---------------------------------------------------------------------------
  // Favoritos Locais (sem login)
  // ---------------------------------------------------------------------------

  Future<List<FavoriteItem>> getFavorites() async {
    final db = await database;
    final rows = await db.query(
      'favorites',
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(FavoriteItem.fromSqliteRow).toList();
  }

  Future<FavoriteItem> upsertFavorite(FavoriteItem item) async {
    final db = await database;
    final kindStr = item.kind == FavoriteKind.stop ? 'stop' : 'route';
    final existing = await db.query(
      'favorites',
      where: 'kind = ? AND ref_code = ?',
      whereArgs: [kindStr, item.refCode],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final id = (existing.first['id'] as num).toInt();
      await db.update(
        'favorites',
        {
          'label': item.label,
          'emoji': item.emoji,
          'sort_order': item.sortOrder,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return FavoriteItem(
        id: id,
        kind: item.kind,
        refCode: item.refCode,
        label: item.label,
        emoji: item.emoji,
        sortOrder: item.sortOrder,
      );
    }

    final id = await db.insert('favorites', item.toSqliteRow());
    return FavoriteItem(
      id: id,
      kind: item.kind,
      refCode: item.refCode,
      label: item.label,
      emoji: item.emoji,
      sortOrder: item.sortOrder,
    );
  }

  Future<void> deleteFavorite(FavoriteKind kind, String refCode) async {
    final db = await database;
    await db.delete(
      'favorites',
      where: 'kind = ? AND ref_code = ?',
      whereArgs: [kind == FavoriteKind.stop ? 'stop' : 'route', refCode],
    );
  }

  // ---------------------------------------------------------------------------
  // Persistência do Modo Viagem + Cronômetro de Integração
  // ---------------------------------------------------------------------------

  Future<void> saveActiveTrip(Map<String, Object?> row) async {
    final db = await database;
    await db.insert(
      'active_trip',
      {'id': 1, ...row},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, Object?>?> loadActiveTrip() async {
    final db = await database;
    final rows = await db.query('active_trip', where: 'id = 1', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> clearActiveTrip() async {
    final db = await database;
    await db.delete('active_trip', where: 'id = 1');
  }
}
