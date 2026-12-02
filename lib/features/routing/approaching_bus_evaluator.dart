import 'dart:math' as math;

import '../../core/utils/polyline_interpolator.dart';
import '../../data/models/live_vehicle.dart';
import '../../data/models/planned_route.dart';

enum BusApproachStage {
  searching,
  enRoute,
  approaching,
  arrived,
}

class ApproachingBusSnapshot {
  const ApproachingBusSnapshot({
    required this.stage,
    this.vehicle,
    this.remainingMeters,
    this.etaSeconds,
    this.stopsAway,
    this.progress = 0.0,
  });

  final BusApproachStage stage;
  final LiveVehicle? vehicle;
  final double? remainingMeters;
  final int? etaSeconds;
  final int? stopsAway;
  final double progress;

  bool get hasLiveVehicle => vehicle != null;
}

class ApproachingBusEvaluator {
  const ApproachingBusEvaluator._();

  static const double approachingMetersThreshold = 500.0;
  static const int approachingSecondsThreshold = 120;
  static const double arrivedMetersThreshold = 120.0;
  static const int arrivedSecondsThreshold = 35;
  static const double maxTrackableMeters = 15000.0;

  static ApproachingBusSnapshot evaluate({
    required RouteLeg leg,
    required List<LiveVehicle> liveVehicles,
    Set<String> ignoredVehiclePrefixes = const {},
  }) {
    final boardStop = leg.boardStop;
    if (boardStop == null || liveVehicles.isEmpty) {
      return const ApproachingBusSnapshot(stage: BusApproachStage.searching);
    }

    final candidates = liveVehicles
        .where((v) => !ignoredVehiclePrefixes.contains(v.vehiclePrefix))
        .toList();
    if (candidates.isEmpty) {
      return const ApproachingBusSnapshot(stage: BusApproachStage.searching);
    }

    LiveVehicle? chosen;
    double? bestRemainingMeters;
    int? bestEtaSeconds;

    for (final v in candidates) {
      final metrics = _computeApproachMetrics(v, leg, boardStop);
      if (metrics == null) continue;
      final (remMeters, etaSec, priorityBoost) = metrics;

      if (chosen == null) {
        chosen = v;
        bestRemainingMeters = remMeters;
        bestEtaSeconds = etaSec;
        continue;
      }

      final currentScore = bestRemainingMeters! -
          (chosen.vehiclePrefix == leg.vehiclePrefix ? 250.0 : 0.0);
      final candidateScore = remMeters - priorityBoost;
      if (candidateScore < currentScore) {
        chosen = v;
        bestRemainingMeters = remMeters;
        bestEtaSeconds = etaSec;
      }
    }

    if (chosen == null || bestRemainingMeters == null) {
      return const ApproachingBusSnapshot(stage: BusApproachStage.searching);
    }

    final clampedMeters = math.max(0.0, bestRemainingMeters);
    final resolvedEta = bestEtaSeconds ??
        _estimateEtaSeconds(clampedMeters, chosen.speedKmh);
    final stopsAway = clampedMeters <= arrivedMetersThreshold
        ? 0
        : (clampedMeters / 350.0).ceil();

    final BusApproachStage stage;
    if (clampedMeters <= arrivedMetersThreshold ||
        resolvedEta <= arrivedSecondsThreshold) {
      stage = BusApproachStage.arrived;
    } else if (clampedMeters <= approachingMetersThreshold ||
        resolvedEta <= approachingSecondsThreshold) {
      stage = BusApproachStage.approaching;
    } else {
      stage = BusApproachStage.enRoute;
    }

    final progress = (1.0 - (clampedMeters / 3000.0)).clamp(0.08, 1.0);

    return ApproachingBusSnapshot(
      stage: stage,
      vehicle: chosen,
      remainingMeters: clampedMeters,
      etaSeconds: resolvedEta,
      stopsAway: stopsAway,
      progress: stage == BusApproachStage.arrived ? 1.0 : progress,
    );
  }

  static (double, int?, double)? _computeApproachMetrics(
    LiveVehicle vehicle,
    RouteLeg leg,
    RouteStopPoint boardStop,
  ) {
    final isPreferredPrefix =
        leg.vehiclePrefix != null && vehicle.vehiclePrefix == leg.vehiclePrefix;
    final priorityBoost = isPreferredPrefix ? 250.0 : 0.0;

    final etaEntry = vehicle.nextStopEtas
        .where((e) => e.stopCode == boardStop.code)
        .firstOrNull;
    if (etaEntry != null && etaEntry.remainingMeters >= -60) {
      return (
        math.max(0.0, etaEntry.remainingMeters.toDouble()),
        etaEntry.etaSeconds,
        priorityBoost,
      );
    }

    if (leg.direction != null &&
        vehicle.direction.isNotEmpty &&
        vehicle.direction != leg.direction &&
        !isPreferredPrefix) {
      return null;
    }

    if (boardStop.distanceMeters > 0 && vehicle.distMeters > 0) {
      final alongRouteMeters = boardStop.distanceMeters - vehicle.distMeters;
      if (alongRouteMeters >= -80 && alongRouteMeters <= maxTrackableMeters) {
        return (math.max(0.0, alongRouteMeters), null, priorityBoost);
      }
      if (alongRouteMeters < -80) {
        return null;
      }
    }

    final directMeters = PolylineInterpolator.haversineMeters(
      vehicle.lat,
      vehicle.lng,
      boardStop.lat,
      boardStop.lng,
    );
    if (directMeters <= maxTrackableMeters) {
      return (directMeters, null, priorityBoost);
    }

    return null;
  }

  static int _estimateEtaSeconds(double meters, double speedKmh) {
    final speedMps = math.max(speedKmh / 3.6, 4.5);
    return (meters / speedMps).round();
  }
}
