import 'dart:convert';

import 'fleet_status.dart';
import 'live_vehicle.dart';

class TransitRouteSummary {
  const TransitRouteSummary({
    required this.code,
    required this.shortNumber,
    required this.name,
    required this.terminalName,
    this.totalLengthMeters = 0,
    this.turnaroundDistanceMeters = 0,
    this.outboundLabel,
    this.inboundLabel,
    this.color,
    this.polylineCoordinates = const [],
  });

  final String code;
  final String shortNumber;
  final String name;
  final String terminalName;
  final double totalLengthMeters;
  final double turnaroundDistanceMeters;
  final String? outboundLabel;
  final String? inboundLabel;
  final String? color;
  final List<List<double>> polylineCoordinates;

  factory TransitRouteSummary.fromJson(Map<String, dynamic> json) {
    final rawPoly = json['polyline'];
    List<List<double>> coords = const [];
    if (rawPoly is List) {
      coords = rawPoly
          .map(
            (p) => (p as List<dynamic>)
                .map((v) => (v as num).toDouble())
                .toList(),
          )
          .toList();
    } else if (rawPoly is Map<String, dynamic>) {
      final list = rawPoly['coordinates'] as List<dynamic>? ?? const [];
      coords = list
          .map(
            (p) => (p as List<dynamic>)
                .map((v) => (v as num).toDouble())
                .toList(),
          )
          .toList();
    }

    return TransitRouteSummary(
      code: json['code'] as String,
      shortNumber: json['shortNumber'] as String? ?? '',
      name: json['name'] as String? ?? '',
      terminalName: json['terminalName'] as String? ?? '',
      totalLengthMeters: (json['totalLengthMeters'] as num?)?.toDouble() ?? 0,
      turnaroundDistanceMeters:
          (json['turnaroundDistanceMeters'] as num?)?.toDouble() ?? 0,
      outboundLabel: json['outboundLabel'] as String?,
      inboundLabel: json['inboundLabel'] as String?,
      color: json['color'] as String?,
      polylineCoordinates: coords,
    );
  }

  Map<String, Object?> toSqliteRow() => {
        'code': code,
        'short_number': shortNumber,
        'name': name,
        'terminal_name': terminalName,
        'total_length_meters': totalLengthMeters,
        'turnaround_distance_meters': turnaroundDistanceMeters,
        'outbound_label': outboundLabel,
        'inbound_label': inboundLabel,
        'color': color,
        'polyline_json':
            polylineCoordinates.isNotEmpty ? jsonEncode(polylineCoordinates) : null,
      };

  factory TransitRouteSummary.fromSqliteRow(Map<String, Object?> row) {
    List<List<double>> coords = const [];
    final polyStr = row['polyline_json'] as String?;
    if (polyStr != null && polyStr.isNotEmpty) {
      try {
        final decoded = jsonDecode(polyStr) as List<dynamic>;
        coords = decoded
            .map(
              (p) => (p as List<dynamic>)
                  .map((v) => (v as num).toDouble())
                  .toList(),
            )
            .toList();
      } catch (_) {}
    }

    return TransitRouteSummary(
      code: row['code'] as String,
      shortNumber: row['short_number'] as String,
      name: row['name'] as String,
      terminalName: row['terminal_name'] as String,
      totalLengthMeters:
          (row['total_length_meters'] as num?)?.toDouble() ?? 0,
      turnaroundDistanceMeters:
          (row['turnaround_distance_meters'] as num?)?.toDouble() ?? 0,
      outboundLabel: row['outbound_label'] as String?,
      inboundLabel: row['inbound_label'] as String?,
      color: row['color'] as String?,
      polylineCoordinates: coords,
    );
  }
}

class OrderedRouteStop {
  const OrderedRouteStop({
    required this.code,
    required this.stopSequence,
    required this.distanceMeters,
    required this.direction,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    this.nickname,
    this.estimatedTravelSeconds,
  });

  final String code;
  final int stopSequence;
  final double distanceMeters;
  final String direction; // 'outbound' | 'inbound'
  final String name;
  final String? nickname;
  final String address;
  final double lat;
  final double lng;
  final int? estimatedTravelSeconds;

  String get displayLabel =>
      (nickname != null && nickname!.trim().isNotEmpty) ? nickname! : name;

  factory OrderedRouteStop.fromJson(Map<String, dynamic> json) {
    return OrderedRouteStop(
      code: json['code'] as String,
      stopSequence: (json['stopSequence'] as num).toInt(),
      distanceMeters: (json['distanceMeters'] as num).toDouble(),
      direction: json['direction'] as String? ?? 'outbound',
      name: json['name'] as String? ?? '',
      nickname: json['nickname'] as String?,
      address: json['address'] as String? ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      estimatedTravelSeconds:
          (json['estimatedTravelSeconds'] as num?)?.toInt(),
    );
  }
}

class RouteScheduleEntry {
  const RouteScheduleEntry({
    required this.company,
    required this.departureTime,
  });

  final String company;
  final DateTime departureTime;

  factory RouteScheduleEntry.fromJson(Map<String, dynamic> json) {
    return RouteScheduleEntry(
      company: json['company'] as String? ?? '',
      departureTime: DateTime.parse(json['departureTime'] as String),
    );
  }
}

class PunctualityHourStat {
  const PunctualityHourStat({
    required this.hour,
    required this.avgDelayMinutes,
    required this.samples,
  });

  final int hour;
  final double avgDelayMinutes;
  final int samples;

  factory PunctualityHourStat.fromJson(Map<String, dynamic> json) {
    return PunctualityHourStat(
      hour: (json['hour'] as num).toInt(),
      avgDelayMinutes: (json['avgDelayMinutes'] as num).toDouble(),
      samples: (json['samples'] as num).toInt(),
    );
  }
}

class PunctualityStats {
  const PunctualityStats({
    required this.routeCode,
    required this.ready,
    required this.sampleDays,
    required this.requiredDays,
    required this.samples,
    required this.byHour,
    required this.insights,
  });

  final String routeCode;
  final bool ready;
  final int sampleDays;
  final int requiredDays;
  final int samples;
  final List<PunctualityHourStat> byHour;
  final List<String> insights;

  factory PunctualityStats.fromJson(Map<String, dynamic> json) {
    return PunctualityStats(
      routeCode: json['routeCode'] as String? ?? '',
      ready: json['ready'] as bool? ?? false,
      sampleDays: (json['sampleDays'] as num?)?.toInt() ?? 0,
      requiredDays: (json['requiredDays'] as num?)?.toInt() ?? 3,
      samples: (json['samples'] as num?)?.toInt() ?? 0,
      byHour: (json['byHour'] as List<dynamic>? ?? const [])
          .map((e) => PunctualityHourStat.fromJson(e as Map<String, dynamic>))
          .toList(),
      insights: (json['insights'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class TransitRouteDetails {
  const TransitRouteDetails({
    required this.summary,
    required this.polylineCoordinates,
    required this.stops,
    required this.schedules,
    this.initialLiveVehicles = const [],
    this.fleetStatus,
    this.estimatedTripDurationSeconds,
  });

  final TransitRouteSummary summary;
  final List<List<double>> polylineCoordinates;
  final List<OrderedRouteStop> stops;
  final List<RouteScheduleEntry> schedules;
  final List<LiveVehicle> initialLiveVehicles;
  final FleetOperatingStatus? fleetStatus;
  final int? estimatedTripDurationSeconds;

  factory TransitRouteDetails.fromJson(Map<String, dynamic> json) {
    final summary = TransitRouteSummary.fromJson(json);
    final rawStops = json['stops'] as List<dynamic>? ?? const [];
    final rawSchedules = json['schedules'] as List<dynamic>? ?? const [];
    final rawLive = json['liveVehicles'] as List<dynamic>? ?? const [];
    final rawFleet = json['fleetStatus'] as Map<String, dynamic>?;

    return TransitRouteDetails(
      summary: summary,
      polylineCoordinates: summary.polylineCoordinates,
      stops: rawStops
          .map((s) => OrderedRouteStop.fromJson(s as Map<String, dynamic>))
          .toList(),
      schedules: rawSchedules
          .map((sc) => RouteScheduleEntry.fromJson(sc as Map<String, dynamic>))
          .toList(),
      initialLiveVehicles: rawLive
          .map((v) => LiveVehicle.fromJson(v as Map<String, dynamic>))
          .toList(),
      fleetStatus:
          rawFleet != null ? FleetOperatingStatus.fromJson(rawFleet) : null,
      estimatedTripDurationSeconds:
          (json['estimatedTripDurationSeconds'] as num?)?.toInt(),
    );
  }
}
