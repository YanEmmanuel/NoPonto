class FleetOperatingStatus {
  const FleetOperatingStatus({
    required this.isOperating,
    required this.statusCode,
    required this.scheduleSource,
    required this.firstDeparture,
    required this.lastDeparture,
    required this.estimatedEndOfService,
    required this.message,
    this.nextDepartureAt,
    this.nextDepartureLocal,
    this.nextDepartureDayLabel,
    this.minutesUntilNextDeparture,
    this.activeScheduledTripsCount = 0,
  });

  final bool isOperating;
  final String statusCode; // 'operating' | 'night_service' | 'starting_soon' | 'out_of_service'
  final String scheduleSource; // 'semob_official' | 'semob_teteu_night' | 'semob_sibling' | 'semob_default'
  final String firstDeparture;
  final String lastDeparture;
  final String estimatedEndOfService;
  final DateTime? nextDepartureAt;
  final String? nextDepartureLocal;
  final String? nextDepartureDayLabel;
  final int? minutesUntilNextDeparture;
  final int activeScheduledTripsCount;
  final String message;

  bool get isNightService => statusCode == 'night_service';
  bool get isStartingSoon => statusCode == 'starting_soon';
  bool get isOutOfService => !isOperating;

  String get sourceLabel {
    switch (scheduleSource) {
      case 'semob_official':
        return 'Ficha SEMOB/SINTUR';
      case 'semob_teteu_night':
        return 'Ficha Noturna Tetéu';
      case 'semob_sibling':
        return 'Ficha SEMOB (linha base)';
      default:
        return 'Horário padrão SEMOB-JP';
    }
  }

  String? get returnShortLabel {
    if (nextDepartureLocal == null) return null;
    if (nextDepartureDayLabel != null && nextDepartureDayLabel!.isNotEmpty) {
      return 'Volta $nextDepartureDayLabel às $nextDepartureLocal';
    }
    return 'Volta às $nextDepartureLocal';
  }

  factory FleetOperatingStatus.fromJson(Map<String, dynamic> json) {
    return FleetOperatingStatus(
      isOperating: json['isOperating'] as bool? ?? true,
      statusCode: json['statusCode'] as String? ?? 'operating',
      scheduleSource: json['scheduleSource'] as String? ?? 'semob_official',
      firstDeparture: json['firstDeparture'] as String? ?? '05:00',
      lastDeparture: json['lastDeparture'] as String? ?? '21:00',
      estimatedEndOfService: json['estimatedEndOfService'] as String? ?? '22:00',
      nextDepartureAt: json['nextDepartureAt'] != null
          ? DateTime.tryParse(json['nextDepartureAt'] as String)
          : null,
      nextDepartureLocal: json['nextDepartureLocal'] as String?,
      nextDepartureDayLabel: json['nextDepartureDayLabel'] as String?,
      minutesUntilNextDeparture:
          (json['minutesUntilNextDeparture'] as num?)?.toInt(),
      activeScheduledTripsCount:
          (json['activeScheduledTripsCount'] as num?)?.toInt() ?? 0,
      message: json['message'] as String? ?? '',
    );
  }
}
