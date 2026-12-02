import 'fleet_status.dart';

class VehicleStopEtaModel {
  const VehicleStopEtaModel({
    required this.stopCode,
    required this.distanceMeters,
    required this.remainingMeters,
    required this.etaSeconds,
  });

  final String stopCode;
  final double distanceMeters;
  final int remainingMeters;
  final int etaSeconds;

  factory VehicleStopEtaModel.fromJson(Map<String, dynamic> json) {
    return VehicleStopEtaModel(
      stopCode: json['stopCode'] as String,
      distanceMeters: (json['distanceMeters'] as num).toDouble(),
      remainingMeters: (json['remainingMeters'] as num).toInt(),
      etaSeconds: (json['etaSeconds'] as num).toInt(),
    );
  }
}

class LiveVehicle {
  const LiveVehicle({
    required this.vehiclePrefix,
    required this.routeCode,
    required this.lat,
    required this.lng,
    required this.bearing,
    required this.speedKmh,
    required this.direction,
    required this.distMeters,
    required this.shapeProgress,
    required this.lastSeenAt,
    required this.lastMovedAt,
    required this.freshness,
    required this.source,
    this.directionLabel,
    this.occupancy,
    this.acStatus,
    this.incident,
    this.trafficCondition,
    this.scheduledDepartureLabel,
    this.nextStopEtas = const [],
  });

  final String vehiclePrefix;
  final String routeCode;
  final double lat;
  final double lng;
  final double bearing;
  final double speedKmh;
  final String direction; // 'outbound' | 'inbound'
  final String? directionLabel; // ex: "→ Terminal do Varadouro"
  final double distMeters;
  final double shapeProgress;
  final DateTime lastSeenAt;
  final DateTime lastMovedAt;
  final String freshness; // 'live' | 'delayed' | 'stale'
  final String source; // 'official' | 'crowd' | 'simulated'
  final String? occupancy; // 'empty' | 'moderate' | 'full'
  final String? acStatus; // 'cold' | 'broken'
  final String? incident; // 'broken_down' | 'skipped_stop'
  final String? trafficCondition; // 'free' | 'moderate' | 'heavy'
  final String? scheduledDepartureLabel; // ex: "07:30"
  final List<VehicleStopEtaModel> nextStopEtas;

  bool get isSimulated => source == 'simulated';
  bool get isCrowd => source == 'crowd';

  factory LiveVehicle.fromJson(Map<String, dynamic> json) {
    final rawEtas = json['nextStopEtas'] as List<dynamic>? ?? const [];
    return LiveVehicle(
      vehiclePrefix: json['vehiclePrefix'] as String,
      routeCode: json['routeCode'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      bearing: (json['bearing'] as num?)?.toDouble() ?? 0.0,
      speedKmh: (json['speedKmh'] as num?)?.toDouble() ?? 0.0,
      direction: json['direction'] as String? ?? 'outbound',
      directionLabel: json['directionLabel'] as String?,
      distMeters: (json['distMeters'] as num?)?.toDouble() ?? 0.0,
      shapeProgress: (json['shapeProgress'] as num?)?.toDouble() ?? 0.0,
      lastSeenAt: DateTime.parse(json['lastSeenAt'] as String),
      lastMovedAt: DateTime.parse(
        (json['lastMovedAt'] as String?) ?? (json['lastSeenAt'] as String),
      ),
      freshness: json['freshness'] as String? ?? 'live',
      source: json['source'] as String? ?? 'official',
      occupancy: json['occupancy'] as String?,
      acStatus: json['acStatus'] as String?,
      incident: json['incident'] as String?,
      trafficCondition: json['trafficCondition'] as String?,
      scheduledDepartureLabel: json['scheduledDepartureLabel'] as String?,
      nextStopEtas: rawEtas
          .map((e) => VehicleStopEtaModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class VehiclesUpdateEvent {
  const VehiclesUpdateEvent({
    required this.routeCode,
    required this.serverTime,
    required this.pollingIntervalMs,
    required this.vehicles,
    this.fleetStatus,
  });

  final String routeCode;
  final DateTime serverTime;
  final int pollingIntervalMs;
  final List<LiveVehicle> vehicles;
  final FleetOperatingStatus? fleetStatus;

  factory VehiclesUpdateEvent.fromJson(Map<String, dynamic> json) {
    final rawVehicles = json['vehicles'] as List<dynamic>? ?? const [];
    final rawFleet = json['fleetStatus'] as Map<String, dynamic>?;
    return VehiclesUpdateEvent(
      routeCode: json['routeCode'] as String,
      serverTime: DateTime.parse(json['serverTime'] as String),
      pollingIntervalMs: (json['pollingIntervalMs'] as num?)?.toInt() ?? 10000,
      vehicles: rawVehicles
          .map((v) => LiveVehicle.fromJson(v as Map<String, dynamic>))
          .toList(),
      fleetStatus:
          rawFleet != null ? FleetOperatingStatus.fromJson(rawFleet) : null,
    );
  }
}

class StopPresenceEvent {
  const StopPresenceEvent({
    required this.stopCode,
    required this.waitingCount,
  });

  final String stopCode;
  final int waitingCount;

  factory StopPresenceEvent.fromJson(Map<String, dynamic> json) {
    return StopPresenceEvent(
      stopCode: json['stopCode'] as String? ?? '',
      waitingCount: (json['waitingCount'] as num?)?.toInt() ?? 0,
    );
  }
}
