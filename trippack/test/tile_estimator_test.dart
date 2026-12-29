import 'package:flutter_test/flutter_test.dart';
import 'package:trippack/core/config/app_config.dart';
import 'package:trippack/core/utils/tile_estimator.dart';

void main() {
  test('small route builds a single area within OpenFreeMap limits', () {
    final areas = buildDayMapAreas(
      dayIndex: 0,
      points: const [
        GeoPoint(12.4244, 75.7382),
        GeoPoint(12.4500, 75.7600),
      ],
    );

    expect(areas.length, 1);
    expect(areas.first.label, 'Day 1 area');
    expect(areas.first.estimate.withinLimits, isTrue);
    expect(areas.first.estimate.tileCount, lessThanOrEqualTo(AppConfig.maxAreaTiles));
    expect(areas.first.estimate.estimatedMb, lessThanOrEqualTo(AppConfig.maxAreaEstimatedMb));
  });

  test('large region splits into multiple areas under limits', () {
    final huge = const GeoBounds(
      south: 11.0,
      west: 74.0,
      north: 14.0,
      east: 77.0,
    );
    final rawEstimate = estimateTiles(huge);
    expect(rawEstimate.withinLimits, isFalse);

    final parts = splitBoundsToFit(huge);
    expect(parts.length, greaterThan(1));
    for (final p in parts) {
      expect(estimateTiles(p).withinLimits, isTrue);
    }
  });

  test('haversine computes approximate distance between cities', () {
    final km = haversineKm(
      const GeoPoint(12.9716, 77.5946), // Bengaluru
      const GeoPoint(12.4244, 75.7382), // Madikeri
    );
    expect(km, greaterThan(190));
    expect(km, lessThan(225));
  });
}
