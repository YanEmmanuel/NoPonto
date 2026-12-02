import 'dart:math' as math;

import '../../data/models/live_vehicle.dart';
import 'polyline_interpolator.dart';

class VehicleMotionTrack {
  VehicleMotionTrack({
    required this.vehiclePrefix,
    required this.currentDistMeters,
    required this.reportedDistMeters,
    required this.fromLat,
    required this.fromLng,
    required this.toLat,
    required this.toLng,
    required this.bearing,
    required this.direction,
    required this.source,
    required this.lastSeenAt,
    required this.lastMovedAt,
    required this.reportedAtMs,
    required this.lastTickMs,
    required this.currentSpeedMps,
    required this.cruisingSpeedMps,
    required this.durationMs,
  });

  final String vehiclePrefix;
  double currentDistMeters;
  double reportedDistMeters;
  double fromLat;
  double fromLng;
  double toLat;
  double toLng;
  double bearing;
  String direction;
  String source;
  DateTime lastSeenAt;
  DateTime lastMovedAt;
  int reportedAtMs;
  int lastTickMs;
  double currentSpeedMps;
  double cruisingSpeedMps;
  int durationMs;
}

class LiveVehicleMotionEngine {
  static const double maxLeadMeters = 280.0;
  static const double maxLeadSeconds = 26.0;
  static const double defaultCruisingSpeedMps = 5.4;
  static const double maxBusSpeedMps = 16.5;
  static const double stationaryThresholdSec = 55.0;
  static const double staleSignalThresholdSec = 50.0;

  final Map<String, VehicleMotionTrack> _tracks = {};
  List<double> _stopDistancesMeters = const [];

  bool get isEmpty => _tracks.isEmpty;
  bool get isNotEmpty => _tracks.isNotEmpty;

  VehicleMotionTrack? trackFor(String prefix) => _tracks[prefix];

  void clear() {
    _tracks.clear();
    _stopDistancesMeters = const [];
  }

  void setStopDistances(List<double> distances) {
    _stopDistancesMeters = distances;
  }

  void syncVehicles({
    required List<LiveVehicle> vehicles,
    required int pollingIntervalMs,
    required int nowMs,
  }) {
    final activePrefixes = vehicles.map((v) => v.vehiclePrefix).toSet();
    _tracks.removeWhere((key, _) => !activePrefixes.contains(key));

    final clampedDuration = pollingIntervalMs.clamp(2500, 12000);

    for (final v in vehicles) {
      final existing = _tracks[v.vehiclePrefix];
      final reportedSpeedMps = (v.speedKmh / 3.6).clamp(0.0, maxBusSpeedMps);
      final signalAgeSec =
          math.max(0.0, (nowMs - v.lastSeenAt.millisecondsSinceEpoch) / 1000.0);
      final stationarySec = math.max(
        0.0,
        (nowMs - v.lastMovedAt.millisecondsSinceEpoch) / 1000.0,
      );
      final isFresh = signalAgeSec <= staleSignalThresholdSec;
      final isStationary =
          stationarySec > stationaryThresholdSec && reportedSpeedMps < 1.2;

      if (existing == null) {
        final initialCruise = (!isFresh || isStationary)
            ? 0.0
            : (reportedSpeedMps >= 1.8
                ? reportedSpeedMps
                : defaultCruisingSpeedMps);

        _tracks[v.vehiclePrefix] = VehicleMotionTrack(
          vehiclePrefix: v.vehiclePrefix,
          currentDistMeters: v.distMeters,
          reportedDistMeters: v.distMeters,
          fromLat: v.lat,
          fromLng: v.lng,
          toLat: v.lat,
          toLng: v.lng,
          bearing: v.bearing,
          direction: v.direction,
          source: v.source,
          lastSeenAt: v.lastSeenAt,
          lastMovedAt: v.lastMovedAt,
          reportedAtMs: nowMs,
          lastTickMs: nowMs,
          currentSpeedMps: initialCruise,
          cruisingSpeedMps: initialCruise,
          durationMs: clampedDuration,
        );
        continue;
      }

      final prevReportedDist = existing.reportedDistMeters;
      final distDelta = v.distMeters - prevReportedDist;
      final elapsedSec =
          math.max(1.0, (nowMs - existing.reportedAtMs) / 1000.0);
      final hasNewPosition = distDelta.abs() >= 3.0;

      if (hasNewPosition) {
        existing.reportedAtMs = nowMs;
        existing.reportedDistMeters = v.distMeters;
        existing.fromLat = existing.toLat;
        existing.fromLng = existing.toLng;
        existing.toLat = v.lat;
        existing.toLng = v.lng;
      }

      double nextCruise = existing.cruisingSpeedMps;
      if (!isFresh || isStationary) {
        nextCruise = 0.0;
      } else if (hasNewPosition && distDelta > 5.0 && distDelta < 700.0) {
        final measuredSpeedMps =
            (distDelta / elapsedSec).clamp(2.2, maxBusSpeedMps);
        final blended = reportedSpeedMps >= 1.8
            ? (measuredSpeedMps * 0.65 + reportedSpeedMps * 0.35)
            : measuredSpeedMps;
        nextCruise = existing.cruisingSpeedMps > 0.5
            ? (existing.cruisingSpeedMps * 0.4 + blended * 0.6)
            : blended;
      } else if (reportedSpeedMps >= 1.8) {
        nextCruise = existing.cruisingSpeedMps > 0.5
            ? (existing.cruisingSpeedMps * 0.5 + reportedSpeedMps * 0.5)
            : reportedSpeedMps;
      } else if (existing.cruisingSpeedMps < 1.5 && isFresh && !isStationary) {
        nextCruise = defaultCruisingSpeedMps;
      }

      final renderError = v.distMeters - existing.currentDistMeters;
      if (renderError.abs() > 650.0 ||
          (distDelta < -180.0 && existing.direction != v.direction)) {
        existing.currentDistMeters = v.distMeters;
        existing.reportedDistMeters = v.distMeters;
        existing.fromLat = v.lat;
        existing.fromLng = v.lng;
        existing.toLat = v.lat;
        existing.toLng = v.lng;
      }

      existing.bearing = v.bearing;
      existing.direction = v.direction;
      existing.source = v.source;
      existing.lastSeenAt = v.lastSeenAt;
      existing.lastMovedAt = v.lastMovedAt;
      existing.cruisingSpeedMps = nextCruise.clamp(0.0, maxBusSpeedMps);
      existing.durationMs = clampedDuration;
    }
  }

  Map<String, InterpolatedPose> step({
    required int nowMs,
    required PolylineInterpolator? interpolator,
  }) {
    final poses = <String, InterpolatedPose>{};
    final routeLen =
        interpolator != null && !interpolator.isEmpty
            ? interpolator.totalLengthMeters
            : null;

    for (final entry in _tracks.entries) {
      final track = entry.value;
      final dtSec =
          ((nowMs - track.lastTickMs) / 1000.0).clamp(0.0, 0.25);
      track.lastTickMs = nowMs;

      if (interpolator != null && !interpolator.isEmpty && routeLen != null) {
        final secSinceReport =
            math.max(0.0, (nowMs - track.reportedAtMs) / 1000.0);
        final signalAgeSec = math.max(
          0.0,
          (nowMs - track.lastSeenAt.millisecondsSinceEpoch) / 1000.0,
        );

        final freshnessScale = signalAgeSec <= 30.0
            ? 1.0
            : signalAgeSec <= staleSignalThresholdSec
                ? (staleSignalThresholdSec - signalAgeSec) / 20.0
                : 0.0;

        final effectiveLeadSec = math.min(secSinceReport, maxLeadSeconds);
        final rawLeadMeters =
            track.cruisingSpeedMps * effectiveLeadSec * freshnessScale;
        final cappedLeadMeters = math.min(maxLeadMeters, rawLeadMeters);
        final expectedDist = math.min(
          routeLen,
          track.reportedDistMeters + cappedLeadMeters,
        );

        final error = expectedDist - track.currentDistMeters;

        double targetSpeedMps;
        if (error > 12.0) {
          final catchUpBoost = (error * 0.26).clamp(0.0, 7.5);
          targetSpeedMps =
              math.min(maxBusSpeedMps, track.cruisingSpeedMps + catchUpBoost);
        } else if (error >= -12.0) {
          final leadFraction = cappedLeadMeters / maxLeadMeters;
          final taper = leadFraction > 0.72
              ? math.max(0.18, 1.0 - (leadFraction - 0.72) / 0.28)
              : 1.0;
          targetSpeedMps = track.cruisingSpeedMps * freshnessScale * taper;
        } else if (error >= -150.0) {
          targetSpeedMps = math.min(track.cruisingSpeedMps * 0.22, 1.2);
        } else {
          targetSpeedMps = 0.0;
        }

        if (_isApproachingStop(track.currentDistMeters) &&
            targetSpeedMps > 2.8) {
          targetSpeedMps *= 0.68;
        }

        final accelAlpha = (dtSec * 3.2).clamp(0.0, 1.0);
        track.currentSpeedMps +=
            (targetSpeedMps - track.currentSpeedMps) * accelAlpha;
        if (track.currentSpeedMps < 0.05) {
          track.currentSpeedMps = 0.0;
        }

        track.currentDistMeters = (track.currentDistMeters +
                track.currentSpeedMps * dtSec)
            .clamp(0.0, routeLen);

        poses[entry.key] = interpolator.sampleAtDistance(
          track.currentDistMeters,
        );
      } else {
        final t =
            ((nowMs - track.reportedAtMs) / track.durationMs).clamp(0.0, 1.0);
        poses[entry.key] = PolylineInterpolator.lerpLatLng(
          fromLat: track.fromLat,
          fromLng: track.fromLng,
          toLat: track.toLat,
          toLng: track.toLng,
          t: t,
          fallbackBearing: track.bearing,
        );
      }
    }

    return poses;
  }

  bool _isApproachingStop(double distMeters) {
    for (final stopDist in _stopDistancesMeters) {
      final ahead = stopDist - distMeters;
      if (ahead >= -8.0 && ahead <= 38.0) {
        return true;
      }
      if (stopDist > distMeters + 45.0) {
        break;
      }
    }
    return false;
  }
}
