class ActiveTripState {
  const ActiveTripState({
    required this.routeCode,
    required this.routeShortNumber,
    required this.routeName,
    required this.vehiclePrefix,
    required this.destinationStopCode,
    required this.destinationStopName,
    required this.destinationDistanceMeters,
    required this.boardedAt,
    required this.integrationMinutes,
    required this.integrationCardName,
    this.startDistanceMeters = 0,
    this.currentDistanceMeters = 0,
    this.stopsRemaining,
    this.remainingMeters,
    this.etaSeconds,
    this.alarmTriggered = false,
    this.alarmDismissed = false,
    this.isCompleted = false,
    this.crowdsourceEnabled = false,
    this.occupancy,
    this.acStatus,
    this.incident,
  });

  final String routeCode;
  final String routeShortNumber;
  final String routeName;
  final String vehiclePrefix;
  final String destinationStopCode;
  final String destinationStopName;
  final double destinationDistanceMeters;
  final double startDistanceMeters;
  final double currentDistanceMeters;
  final int? stopsRemaining;
  final double? remainingMeters;
  final int? etaSeconds;
  final DateTime boardedAt;
  final int integrationMinutes;
  final String integrationCardName;
  final bool alarmTriggered;
  final bool alarmDismissed;
  final bool isCompleted;
  final bool crowdsourceEnabled;
  final String? occupancy;
  final String? acStatus;
  final String? incident;

  double get progress {
    final total = destinationDistanceMeters - startDistanceMeters;
    if (total <= 10) return 1.0;
    return ((currentDistanceMeters - startDistanceMeters) / total)
        .clamp(0.0, 1.0);
  }

  /// Tempo restante da janela de integração tarifária (ex: 120 min do Passe Legal).
  Duration remainingIntegration(DateTime now) {
    final expiresAt = boardedAt.add(Duration(minutes: integrationMinutes));
    final diff = expiresAt.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get showAlarmBanner => alarmTriggered && !alarmDismissed;

  ActiveTripState copyWith({
    double? startDistanceMeters,
    double? currentDistanceMeters,
    int? stopsRemaining,
    double? remainingMeters,
    int? etaSeconds,
    bool? alarmTriggered,
    bool? alarmDismissed,
    bool? isCompleted,
    bool? crowdsourceEnabled,
    String? occupancy,
    String? acStatus,
    String? incident,
  }) {
    return ActiveTripState(
      routeCode: routeCode,
      routeShortNumber: routeShortNumber,
      routeName: routeName,
      vehiclePrefix: vehiclePrefix,
      destinationStopCode: destinationStopCode,
      destinationStopName: destinationStopName,
      destinationDistanceMeters: destinationDistanceMeters,
      boardedAt: boardedAt,
      integrationMinutes: integrationMinutes,
      integrationCardName: integrationCardName,
      startDistanceMeters: startDistanceMeters ?? this.startDistanceMeters,
      currentDistanceMeters:
          currentDistanceMeters ?? this.currentDistanceMeters,
      stopsRemaining: stopsRemaining ?? this.stopsRemaining,
      remainingMeters: remainingMeters ?? this.remainingMeters,
      etaSeconds: etaSeconds ?? this.etaSeconds,
      alarmTriggered: alarmTriggered ?? this.alarmTriggered,
      alarmDismissed: alarmDismissed ?? this.alarmDismissed,
      isCompleted: isCompleted ?? this.isCompleted,
      crowdsourceEnabled: crowdsourceEnabled ?? this.crowdsourceEnabled,
      occupancy: occupancy ?? this.occupancy,
      acStatus: acStatus ?? this.acStatus,
      incident: incident ?? this.incident,
    );
  }

  Map<String, Object?> toSqliteRow() => {
        'route_code': routeCode,
        'route_short_number': routeShortNumber,
        'route_name': routeName,
        'vehicle_prefix': vehiclePrefix,
        'destination_stop_code': destinationStopCode,
        'destination_stop_name': destinationStopName,
        'destination_distance_meters': destinationDistanceMeters,
        'boarded_at': boardedAt.toUtc().toIso8601String(),
        'integration_minutes': integrationMinutes,
        'alarm_triggered': alarmTriggered ? 1 : 0,
      };

  factory ActiveTripState.fromSqliteRow(
    Map<String, Object?> row, {
    String integrationCardName = 'Passe Legal',
    bool crowdsourceEnabled = false,
  }) {
    return ActiveTripState(
      routeCode: row['route_code'] as String,
      routeShortNumber: row['route_short_number'] as String,
      routeName: row['route_name'] as String,
      vehiclePrefix: row['vehicle_prefix'] as String,
      destinationStopCode: row['destination_stop_code'] as String,
      destinationStopName: row['destination_stop_name'] as String,
      destinationDistanceMeters:
          (row['destination_distance_meters'] as num).toDouble(),
      boardedAt: DateTime.parse(row['boarded_at'] as String),
      integrationMinutes: (row['integration_minutes'] as num?)?.toInt() ?? 120,
      integrationCardName: integrationCardName,
      alarmTriggered: ((row['alarm_triggered'] as num?)?.toInt() ?? 0) == 1,
      crowdsourceEnabled: crowdsourceEnabled,
    );
  }
}
