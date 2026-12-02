import 'dart:math' as math;

class InterpolatedPose {
  const InterpolatedPose({
    required this.lat,
    required this.lng,
    required this.bearing,
    required this.distMeters,
  });

  final double lat;
  final double lng;
  final double bearing;
  final double distMeters;
}

class PolylineInterpolator {
  PolylineInterpolator(this.coordinates) {
    _cumulativeMeters = <double>[0];
    double acc = 0;
    for (int i = 1; i < coordinates.length; i++) {
      final prev = coordinates[i - 1];
      final curr = coordinates[i];
      acc += haversineMeters(prev[1], prev[0], curr[1], curr[0]);
      _cumulativeMeters.add(acc);
    }
    totalLengthMeters = acc;
  }

  final List<List<double>> coordinates;
  late final List<double> _cumulativeMeters;
  late final double totalLengthMeters;

  bool get isEmpty => coordinates.length < 2 || totalLengthMeters <= 0;

  InterpolatedPose sampleAtDistance(double targetMeters) {
    if (coordinates.isEmpty) {
      return const InterpolatedPose(lat: 0, lng: 0, bearing: 0, distMeters: 0);
    }
    if (coordinates.length == 1 || totalLengthMeters <= 0) {
      return InterpolatedPose(
        lat: coordinates.first[1],
        lng: coordinates.first[0],
        bearing: 0,
        distMeters: 0,
      );
    }

    final clamped = targetMeters.clamp(0.0, totalLengthMeters);

    int low = 0;
    int high = _cumulativeMeters.length - 1;
    while (low < high - 1) {
      final mid = (low + high) >> 1;
      if (_cumulativeMeters[mid] <= clamped) {
        low = mid;
      } else {
        high = mid;
      }
    }

    final segStartM = _cumulativeMeters[low];
    final segEndM = _cumulativeMeters[high];
    final segLen = math.max(0.0001, segEndM - segStartM);
    final t = ((clamped - segStartM) / segLen).clamp(0.0, 1.0);

    final a = coordinates[low];
    final b = coordinates[high];
    final lng = a[0] + (b[0] - a[0]) * t;
    final lat = a[1] + (b[1] - a[1]) * t;
    final bearing = calculateBearing(a[1], a[0], b[1], b[0]);

    return InterpolatedPose(
      lat: lat,
      lng: lng,
      bearing: bearing,
      distMeters: clamped,
    );
  }

  List<List<double>> sliceBetween(double startMeters, double endMeters) {
    if (isEmpty) return const [];
    final fromM = startMeters.clamp(0.0, totalLengthMeters);
    final toM = endMeters.clamp(0.0, totalLengthMeters);
    if (toM <= fromM + 1.0) return const [];

    final startPose = sampleAtDistance(fromM);
    final endPose = sampleAtDistance(toM);
    final result = <List<double>>[
      [startPose.lng, startPose.lat],
    ];

    for (var i = 0; i < _cumulativeMeters.length; i++) {
      final d = _cumulativeMeters[i];
      if (d > fromM && d < toM) {
        result.add([coordinates[i][0], coordinates[i][1]]);
      }
    }

    result.add([endPose.lng, endPose.lat]);
    return result;
  }

  static InterpolatedPose lerpLatLng({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
    required double t,
    required double fallbackBearing,
  }) {
    final clampedT = t.clamp(0.0, 1.0);
    final lat = fromLat + (toLat - fromLat) * clampedT;
    final lng = fromLng + (toLng - fromLng) * clampedT;
    final dist = haversineMeters(fromLat, fromLng, toLat, toLng);
    final bearing = dist >= 2.0
        ? calculateBearing(fromLat, fromLng, toLat, toLng)
        : fallbackBearing;

    return InterpolatedPose(
      lat: lat,
      lng: lng,
      bearing: bearing,
      distMeters: dist * clampedT,
    );
  }

  static double haversineMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double r = 6371000.0;
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double calculateBearing(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final y = math.sin(_toRad(lng2 - lng1)) * math.cos(_toRad(lat2));
    final x = math.cos(_toRad(lat1)) * math.sin(_toRad(lat2)) -
        math.sin(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.cos(_toRad(lng2 - lng1));
    return (_toDeg(math.atan2(y, x)) + 360) % 360;
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;
  static double _toDeg(double rad) => rad * 180.0 / math.pi;
}
