import 'dart:math' as math;

import '../../data/models/transit_stop.dart';

class StopClusterItem {
  const StopClusterItem({
    required this.lat,
    required this.lng,
    required this.stops,
  });

  final double lat;
  final double lng;
  final List<TransitStop> stops;

  bool get isCluster => stops.length > 1;
  TransitStop get singleStop => stops.first;
}

class FastStopClusterer {
  const FastStopClusterer._();

  static List<StopClusterItem> cluster({
    required List<TransitStop> stops,
    required double zoom,
    int maxVisibleItems = 48,
  }) {
    if (stops.isEmpty) return const [];

    if (zoom >= 15.6) {
      return stops
          .take(maxVisibleItems)
          .map((s) => StopClusterItem(lat: s.lat, lng: s.lng, stops: [s]))
          .toList();
    }

    final cellDeg = 0.0045 * math.pow(2, 14.5 - zoom);
    final buckets = <String, List<TransitStop>>{};

    for (final stop in stops) {
      final gx = (stop.lng / cellDeg).floor();
      final gy = (stop.lat / cellDeg).floor();
      final key = '$gx:$gy';
      (buckets[key] ??= <TransitStop>[]).add(stop);
    }

    final result = <StopClusterItem>[];
    for (final group in buckets.values) {
      double latSum = 0;
      double lngSum = 0;
      for (final s in group) {
        latSum += s.lat;
        lngSum += s.lng;
      }
      result.add(
        StopClusterItem(
          lat: latSum / group.length,
          lng: lngSum / group.length,
          stops: group,
        ),
      );
      if (result.length >= maxVisibleItems) break;
    }

    return result;
  }
}
