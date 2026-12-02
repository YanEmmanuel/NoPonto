class PlaceSuggestion {
  const PlaceSuggestion({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.lat,
    required this.lng,
    this.source = 'osm',
  });

  final String id;
  final String title;
  final String subtitle;
  final double lat;
  final double lng;
  final String source; // 'stop' | 'osm' | 'gps' | 'pin'

  factory PlaceSuggestion.fromJson(Map<String, dynamic> json) {
    return PlaceSuggestion(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      source: json['source'] as String? ?? 'osm',
    );
  }
}

class RouteStopPoint {
  const RouteStopPoint({
    required this.code,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.distanceMeters,
    this.nickname,
  });

  final String code;
  final String name;
  final String? nickname;
  final String address;
  final double lat;
  final double lng;
  final double distanceMeters;

  String get displayLabel =>
      (nickname != null && nickname!.trim().isNotEmpty) ? nickname! : name;

  factory RouteStopPoint.fromJson(Map<String, dynamic> json) {
    return RouteStopPoint(
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nickname: json['nickname'] as String?,
      address: json['address'] as String? ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class RouteLeg {
  const RouteLeg({
    required this.mode,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.polyline,
    this.instruction,
    this.fromLabel,
    this.toLabel,
    this.routeCode,
    this.shortNumber,
    this.routeName,
    this.direction,
    this.directionLabel,
    this.boardStop,
    this.alightStop,
    this.stopsCount = 0,
    this.waitSeconds = 0,
    this.vehiclePrefix,
    this.vehicleSource,
    this.vehicleLastSeenSeconds,
    this.isLive = false,
    this.estimatedBoardTime,
    this.estimatedAlightTime,
  });

  final String mode; // 'WALK' | 'TRANSIT'
  final int distanceMeters;
  final int durationSeconds;
  final List<List<double>> polyline; // [lng, lat][]

  // WALK
  final String? instruction;
  final String? fromLabel;
  final String? toLabel;

  // TRANSIT
  final String? routeCode;
  final String? shortNumber;
  final String? routeName;
  final String? direction;
  final String? directionLabel;
  final RouteStopPoint? boardStop;
  final RouteStopPoint? alightStop;
  final int stopsCount;
  final int waitSeconds;
  final String? vehiclePrefix;
  final String? vehicleSource;
  final int? vehicleLastSeenSeconds;
  final bool isLive;
  final DateTime? estimatedBoardTime;
  final DateTime? estimatedAlightTime;

  bool get isWalk => mode == 'WALK';
  bool get isTransit => mode == 'TRANSIT';

  int get durationMinutes => (durationSeconds / 60).round().clamp(1, 999);

  factory RouteLeg.fromJson(Map<String, dynamic> json) {
    final rawPoly = json['polyline'] as List<dynamic>? ?? const [];
    final poly = rawPoly
        .map(
          (p) => (p as List<dynamic>).map((v) => (v as num).toDouble()).toList(),
        )
        .toList();

    return RouteLeg(
      mode: json['mode'] as String? ?? 'WALK',
      distanceMeters: (json['distanceMeters'] as num?)?.round() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.round() ?? 0,
      polyline: poly,
      instruction: json['instruction'] as String?,
      fromLabel: json['fromLabel'] as String?,
      toLabel: json['toLabel'] as String?,
      routeCode: json['routeCode'] as String?,
      shortNumber: json['shortNumber'] as String?,
      routeName: json['routeName'] as String?,
      direction: json['direction'] as String?,
      directionLabel: json['directionLabel'] as String?,
      boardStop: json['boardStop'] is Map<String, dynamic>
          ? RouteStopPoint.fromJson(json['boardStop'] as Map<String, dynamic>)
          : null,
      alightStop: json['alightStop'] is Map<String, dynamic>
          ? RouteStopPoint.fromJson(json['alightStop'] as Map<String, dynamic>)
          : null,
      stopsCount: (json['stopsCount'] as num?)?.toInt() ?? 0,
      waitSeconds: (json['waitSeconds'] as num?)?.round() ?? 0,
      vehiclePrefix: json['vehiclePrefix'] as String?,
      vehicleSource: json['vehicleSource'] as String?,
      vehicleLastSeenSeconds:
          (json['vehicleLastSeenSeconds'] as num?)?.toInt(),
      isLive: json['isLive'] as bool? ?? false,
      estimatedBoardTime: json['estimatedBoardTime'] != null
          ? DateTime.tryParse(json['estimatedBoardTime'] as String)
          : null,
      estimatedAlightTime: json['estimatedAlightTime'] != null
          ? DateTime.tryParse(json['estimatedAlightTime'] as String)
          : null,
    );
  }
}

class PlannedItinerary {
  const PlannedItinerary({
    required this.id,
    required this.categories,
    required this.primaryCategory,
    required this.totalDurationMinutes,
    required this.totalDurationSeconds,
    required this.walkingMeters,
    required this.totalFareType,
    required this.integrationMinutes,
    required this.integrationCardName,
    required this.reliabilityBadge,
    required this.estimatedDepartureTime,
    required this.estimatedArrivalTime,
    required this.leaveHomeInMinutes,
    required this.leaveHomeInstruction,
    required this.transfersCount,
    required this.legs,
  });

  final String id;
  final List<String> categories; // 'FASTEST' | 'LEAST_WALKING' | 'MOST_RELIABLE'
  final String primaryCategory;
  final int totalDurationMinutes;
  final int totalDurationSeconds;
  final int walkingMeters;
  final String totalFareType; // 'SINGLE' | 'INTEGRATED' | 'TWO_FARES'
  final int integrationMinutes;
  final String integrationCardName;
  final String reliabilityBadge; // 'LIVE_GPS' | 'SCHEDULED'
  final DateTime estimatedDepartureTime;
  final DateTime estimatedArrivalTime;
  final int leaveHomeInMinutes;
  final String leaveHomeInstruction;
  final int transfersCount;
  final List<RouteLeg> legs;

  bool get isLiveGps => reliabilityBadge == 'LIVE_GPS';
  bool get hasFreeIntegration => totalFareType == 'INTEGRATED';

  List<RouteLeg> get transitLegs => legs.where((l) => l.isTransit).toList();

  factory PlannedItinerary.fromJson(Map<String, dynamic> json) {
    return PlannedItinerary(
      id: json['id'] as String? ?? '',
      categories: (json['categories'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      primaryCategory: json['primaryCategory'] as String? ?? 'FASTEST',
      totalDurationMinutes: (json['totalDurationMinutes'] as num?)?.toInt() ?? 0,
      totalDurationSeconds: (json['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      walkingMeters: (json['walkingMeters'] as num?)?.round() ?? 0,
      totalFareType: json['totalFareType'] as String? ?? 'SINGLE',
      integrationMinutes: (json['integrationMinutes'] as num?)?.toInt() ?? 120,
      integrationCardName:
          json['integrationCardName'] as String? ?? 'Passe Legal',
      reliabilityBadge: json['reliabilityBadge'] as String? ?? 'SCHEDULED',
      estimatedDepartureTime: DateTime.parse(
        json['estimatedDepartureTime'] as String,
      ),
      estimatedArrivalTime: DateTime.parse(
        json['estimatedArrivalTime'] as String,
      ),
      leaveHomeInMinutes: (json['leaveHomeInMinutes'] as num?)?.toInt() ?? 0,
      leaveHomeInstruction: json['leaveHomeInstruction'] as String? ?? '',
      transfersCount: (json['transfersCount'] as num?)?.toInt() ?? 0,
      legs: (json['legs'] as List<dynamic>? ?? const [])
          .map((e) => RouteLeg.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class RoutePlanResponse {
  const RoutePlanResponse({
    required this.originLat,
    required this.originLng,
    required this.originLabel,
    required this.destLat,
    required this.destLng,
    required this.destLabel,
    required this.requestedDepartureTime,
    required this.itineraries,
    this.notice,
  });

  final double originLat;
  final double originLng;
  final String originLabel;
  final double destLat;
  final double destLng;
  final String destLabel;
  final DateTime requestedDepartureTime;
  final List<PlannedItinerary> itineraries;
  final String? notice;

  factory RoutePlanResponse.fromJson(Map<String, dynamic> json) {
    final orig = json['origin'] as Map<String, dynamic>? ?? const {};
    final dest = json['destination'] as Map<String, dynamic>? ?? const {};
    return RoutePlanResponse(
      originLat: (orig['lat'] as num?)?.toDouble() ?? 0,
      originLng: (orig['lng'] as num?)?.toDouble() ?? 0,
      originLabel: orig['label'] as String? ?? 'Origem',
      destLat: (dest['lat'] as num?)?.toDouble() ?? 0,
      destLng: (dest['lng'] as num?)?.toDouble() ?? 0,
      destLabel: dest['label'] as String? ?? 'Destino',
      requestedDepartureTime: DateTime.parse(
        json['requestedDepartureTime'] as String,
      ),
      itineraries: (json['itineraries'] as List<dynamic>? ?? const [])
          .map((e) => PlannedItinerary.fromJson(e as Map<String, dynamic>))
          .toList(),
      notice: json['notice'] as String?,
    );
  }
}
