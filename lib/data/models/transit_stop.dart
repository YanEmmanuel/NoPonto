import 'fleet_status.dart';

class StopRouteArrival {
  const StopRouteArrival({
    required this.routeCode,
    required this.shortNumber,
    required this.routeName,
    required this.terminalName,
    required this.direction,
    required this.stopDistanceMeters,
    this.directionLabel,
    this.vehiclePrefix,
    this.etaSeconds,
    this.lastSeenAt,
    this.source = 'official',
    this.scheduledDepartureTime,
    this.fleetStatus,
    this.occupancy,
    this.acStatus,
    this.incident,
  });

  final String routeCode;
  final String shortNumber;
  final String routeName;
  final String terminalName;
  final String direction; // 'outbound' | 'inbound'
  final String? directionLabel;
  final double stopDistanceMeters;
  final String? vehiclePrefix;
  final int? etaSeconds;
  final DateTime? lastSeenAt;
  final String source; // 'official' | 'crowd' | 'simulated'
  final DateTime? scheduledDepartureTime;
  final FleetOperatingStatus? fleetStatus;
  final String? occupancy;
  final String? acStatus;
  final String? incident;

  bool get isLive => lastSeenAt != null && etaSeconds != null;

  factory StopRouteArrival.fromApiJson(Map<String, dynamic> json) {
    // Suporta tanto formato /v1/stops/nearby (`nextArrival`) quanto /v1/stops/:code (`liveArrivals` / `scheduledArrivals`)
    final next = json['nextArrival'] as Map<String, dynamic>?;
    final liveList = json['liveArrivals'] as List<dynamic>?;
    final firstLive = (liveList != null && liveList.isNotEmpty)
        ? liveList.first as Map<String, dynamic>
        : next;

    final schedList = json['scheduledArrivals'] as List<dynamic>?;
    DateTime? schedTime;
    if (schedList != null && schedList.isNotEmpty) {
      final firstSched = schedList.first as Map<String, dynamic>;
      schedTime = DateTime.tryParse(
        (firstSched['estimatedArrival'] ?? firstSched['departureTime'])
                as String? ??
            '',
      );
    }

    return StopRouteArrival(
      routeCode: json['routeCode'] as String,
      shortNumber: json['shortNumber'] as String? ?? '',
      routeName: json['name'] as String? ?? '',
      terminalName: json['terminalName'] as String? ?? '',
      direction: json['direction'] as String? ?? 'outbound',
      directionLabel:
          (firstLive?['directionLabel'] ?? json['directionLabel']) as String?,
      stopDistanceMeters:
          (json['stopDistanceMeters'] as num?)?.toDouble() ?? 0.0,
      vehiclePrefix: firstLive?['vehiclePrefix'] as String?,
      etaSeconds: (firstLive?['etaSeconds'] as num?)?.toInt(),
      lastSeenAt: firstLive?['lastSeenAt'] != null
          ? DateTime.tryParse(firstLive!['lastSeenAt'] as String)
          : null,
      source: firstLive?['source'] as String? ?? 'official',
      scheduledDepartureTime: schedTime,
      fleetStatus: json['fleetStatus'] is Map<String, dynamic>
          ? FleetOperatingStatus.fromJson(
              json['fleetStatus'] as Map<String, dynamic>,
            )
          : null,
      occupancy: firstLive?['occupancy'] as String?,
      acStatus: firstLive?['acStatus'] as String?,
      incident: firstLive?['incident'] as String?,
    );
  }
}

class TransitStop {
  const TransitStop({
    required this.code,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    this.nickname,
    this.walkingDistanceMeters,
    this.waitingCount = 0,
    this.routes = const [],
  });

  final String code;
  final String name;
  final String? nickname;
  final String address;
  final double lat;
  final double lng;
  final double? walkingDistanceMeters;
  final int waitingCount;
  final List<StopRouteArrival> routes;

  String get displayLabel =>
      (nickname != null && nickname!.trim().isNotEmpty) ? nickname! : name;

  TransitStop copyWith({
    int? waitingCount,
    double? walkingDistanceMeters,
    List<StopRouteArrival>? routes,
  }) {
    return TransitStop(
      code: code,
      name: name,
      nickname: nickname,
      address: address,
      lat: lat,
      lng: lng,
      walkingDistanceMeters:
          walkingDistanceMeters ?? this.walkingDistanceMeters,
      waitingCount: waitingCount ?? this.waitingCount,
      routes: routes ?? this.routes,
    );
  }

  factory TransitStop.fromJson(Map<String, dynamic> json) {
    final rawRoutes = json['routes'] as List<dynamic>? ?? const [];
    return TransitStop(
      code: json['code'] as String,
      name: json['name'] as String? ?? '',
      nickname: json['nickname'] as String?,
      address: json['address'] as String? ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      walkingDistanceMeters:
          (json['walkingDistanceMeters'] as num?)?.toDouble(),
      waitingCount: (json['waitingCount'] as num?)?.toInt() ?? 0,
      routes: rawRoutes
          .map((r) => StopRouteArrival.fromApiJson(r as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, Object?> toSqliteRow() => {
        'code': code,
        'name': name,
        'nickname': nickname,
        'address': address,
        'lat': lat,
        'lng': lng,
      };

  factory TransitStop.fromSqliteRow(
    Map<String, Object?> row, {
    double? walkingDistanceMeters,
    List<StopRouteArrival> routes = const [],
  }) {
    return TransitStop(
      code: row['code'] as String,
      name: row['name'] as String,
      nickname: row['nickname'] as String?,
      address: row['address'] as String,
      lat: (row['lat'] as num).toDouble(),
      lng: (row['lng'] as num).toDouble(),
      walkingDistanceMeters: walkingDistanceMeters,
      routes: routes,
    );
  }
}
