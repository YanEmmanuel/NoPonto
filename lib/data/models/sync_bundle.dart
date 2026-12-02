import 'transit_route.dart';
import 'transit_stop.dart';

class BundleRouteStopRow {
  const BundleRouteStopRow({
    required this.routeCode,
    required this.stopCode,
    required this.stopSequence,
    required this.distanceMeters,
    required this.direction,
  });

  final String routeCode;
  final String stopCode;
  final int stopSequence;
  final double distanceMeters;
  final String direction;

  factory BundleRouteStopRow.fromJson(Map<String, dynamic> json) {
    return BundleRouteStopRow(
      routeCode: json['routeCode'] as String,
      stopCode: json['stopCode'] as String,
      stopSequence: (json['stopSequence'] as num).toInt(),
      distanceMeters: (json['distanceMeters'] as num).toDouble(),
      direction: json['direction'] as String? ?? 'outbound',
    );
  }

  Map<String, Object?> toSqliteRow() => {
        'route_code': routeCode,
        'stop_code': stopCode,
        'stop_sequence': stopSequence,
        'distance_meters': distanceMeters,
        'direction': direction,
      };
}

class BundleScheduleRow {
  const BundleScheduleRow({
    required this.routeCode,
    required this.company,
    required this.departureTime,
  });

  final String routeCode;
  final String company;
  final String departureTime;

  factory BundleScheduleRow.fromJson(Map<String, dynamic> json) {
    return BundleScheduleRow(
      routeCode: json['routeCode'] as String,
      company: json['company'] as String? ?? '',
      departureTime: json['departureTime'] as String,
    );
  }

  Map<String, Object?> toSqliteRow() => {
        'route_code': routeCode,
        'company': company,
        'departure_time': departureTime,
      };
}

class SyncBundle {
  const SyncBundle({
    required this.version,
    required this.city,
    required this.generatedAt,
    required this.stops,
    required this.routes,
    required this.routeStops,
    required this.schedules,
  });

  final String version;
  final String city;
  final DateTime generatedAt;
  final List<TransitStop> stops;
  final List<TransitRouteSummary> routes;
  final List<BundleRouteStopRow> routeStops;
  final List<BundleScheduleRow> schedules;

  factory SyncBundle.fromJson(Map<String, dynamic> json) {
    return SyncBundle(
      version: json['version'] as String,
      city: json['city'] as String? ?? 'jpa',
      generatedAt: DateTime.parse(json['generatedAt'] as String),
      stops: (json['stops'] as List<dynamic>? ?? const [])
          .map((s) => TransitStop.fromJson(s as Map<String, dynamic>))
          .toList(),
      routes: (json['routes'] as List<dynamic>? ?? const [])
          .map((r) => TransitRouteSummary.fromJson(r as Map<String, dynamic>))
          .toList(),
      routeStops: (json['routeStops'] as List<dynamic>? ?? const [])
          .map((rs) => BundleRouteStopRow.fromJson(rs as Map<String, dynamic>))
          .toList(),
      schedules: (json['schedules'] as List<dynamic>? ?? const [])
          .map((sc) => BundleScheduleRow.fromJson(sc as Map<String, dynamic>))
          .toList(),
    );
  }
}
