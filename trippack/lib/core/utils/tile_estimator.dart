import 'dart:math' as math;
import '../config/app_config.dart';

class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

class GeoBounds {
  const GeoBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  GeoPoint get center => GeoPoint((south + north) / 2, (west + east) / 2);

  double get widthKm {
    final midLatRad = ((south + north) / 2) * math.pi / 180.0;
    return (east - west).abs() * 111.32 * math.cos(midLatRad).abs();
  }

  double get heightKm => (north - south).abs() * 111.32;
}

class TileEstimate {
  const TileEstimate({
    required this.tileCount,
    required this.estimatedMb,
    required this.withinLimits,
  });

  final int tileCount;
  final double estimatedMb;
  final bool withinLimits;
}

class PlannedMapArea {
  const PlannedMapArea({
    required this.label,
    required this.bounds,
    required this.estimate,
    required this.dayIndex,
  });

  final String label;
  final GeoBounds bounds;
  final TileEstimate estimate;
  final int dayIndex;
}

/// Converts latitude/longitude to Web Mercator slippy-map tile coordinates.
(int x, int y) latLngToTile(double lat, double lng, int zoom) {
  final n = 1 << zoom;
  final clampedLat = lat.clamp(-85.05112878, 85.05112878);
  final latRad = clampedLat * math.pi / 180.0;
  final x = (((lng + 180.0) / 360.0) * n).floor().clamp(0, n - 1);
  final y = ((1.0 -
              math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
          2.0 *
          n)
      .floor()
      .clamp(0, n - 1);
  return (x, y);
}

/// Estimates total vector tiles for [bounds] across zoom levels [minZoom]..[maxZoom].
TileEstimate estimateTiles(
  GeoBounds bounds, {
  int minZoom = 0,
  int maxZoom = 14,
  int maxTiles = AppConfig.maxAreaTiles,
  double maxMb = AppConfig.maxAreaEstimatedMb,
}) {
  var totalTiles = 0;
  for (var z = minZoom; z <= maxZoom; z++) {
    final (x1, y1) = latLngToTile(bounds.north, bounds.west, z);
    final (x2, y2) = latLngToTile(bounds.south, bounds.east, z);
    final cols = (x2 - x1).abs() + 1;
    final rows = (y2 - y1).abs() + 1;
    totalTiles += cols * rows;
  }

  final estimatedMb =
      (totalTiles * AppConfig.estimatedBytesPerVectorTile) / (1024 * 1024);
  return TileEstimate(
    tileCount: totalTiles,
    estimatedMb: double.parse(estimatedMb.toStringAsFixed(2)),
    withinLimits: totalTiles <= maxTiles && estimatedMb <= maxMb,
  );
}

/// Expands a list of points (route polyline or stops) into a bounding box with [marginKm].
GeoBounds buildBoundsWithMargin(
  List<GeoPoint> points, {
  double marginKm = AppConfig.areaMarginKm,
}) {
  if (points.isEmpty) {
    throw ArgumentError('Cannot build map bounds from empty points list.');
  }

  var minLat = points.first.lat;
  var maxLat = points.first.lat;
  var minLng = points.first.lng;
  var maxLng = points.first.lng;

  for (final p in points) {
    if (p.lat < minLat) minLat = p.lat;
    if (p.lat > maxLat) maxLat = p.lat;
    if (p.lng < minLng) minLng = p.lng;
    if (p.lng > maxLng) maxLng = p.lng;
  }

  final latDelta = marginKm / 111.32;
  final midLat = (minLat + maxLat) / 2;
  final cosLat = math.cos(midLat * math.pi / 180.0).abs().clamp(0.1, 1.0);
  final lngDelta = marginKm / (111.32 * cosLat);

  return GeoBounds(
    south: (minLat - latDelta).clamp(-85.0, 85.0),
    west: (minLng - lngDelta).clamp(-180.0, 180.0),
    north: (maxLat + latDelta).clamp(-85.0, 85.0),
    east: (maxLng + lngDelta).clamp(-180.0, 180.0),
  );
}

/// Splits [bounds] recursively along its longer axis until every piece fits
/// within OpenFreeMap's safe limits (<= 2,500 tiles and <= 45 MB by default).
List<GeoBounds> splitBoundsToFit(
  GeoBounds bounds, {
  int minZoom = 0,
  int maxZoom = 14,
  int maxTiles = AppConfig.maxAreaTiles,
  double maxMb = AppConfig.maxAreaEstimatedMb,
  int maxDepth = 6,
}) {
  final result = <GeoBounds>[];

  void recurse(GeoBounds current, int depth) {
    final est = estimateTiles(
      current,
      minZoom: minZoom,
      maxZoom: maxZoom,
      maxTiles: maxTiles,
      maxMb: maxMb,
    );
    if (est.withinLimits || depth >= maxDepth) {
      result.add(current);
      return;
    }

    if (current.widthKm >= current.heightKm) {
      final midLng = (current.west + current.east) / 2;
      recurse(
        GeoBounds(
          south: current.south,
          west: current.west,
          north: current.north,
          east: midLng,
        ),
        depth + 1,
      );
      recurse(
        GeoBounds(
          south: current.south,
          west: midLng,
          north: current.north,
          east: current.east,
        ),
        depth + 1,
      );
    } else {
      final midLat = (current.south + current.north) / 2;
      recurse(
        GeoBounds(
          south: current.south,
          west: current.west,
          north: midLat,
          east: current.east,
        ),
        depth + 1,
      );
      recurse(
        GeoBounds(
          south: midLat,
          west: current.west,
          north: current.north,
          east: current.east,
        ),
        depth + 1,
      );
    }
  }

  recurse(bounds, 0);
  return result;
}

/// Builds user-downloadable map areas for a single trip day.
List<PlannedMapArea> buildDayMapAreas({
  required int dayIndex,
  required List<GeoPoint> points,
  double marginKm = AppConfig.areaMarginKm,
}) {
  if (points.isEmpty) return const [];
  final fullBounds = buildBoundsWithMargin(points, marginKm: marginKm);
  final pieces = splitBoundsToFit(fullBounds);
  final areas = <PlannedMapArea>[];

  for (var i = 0; i < pieces.length; i++) {
    final b = pieces[i];
    final est = estimateTiles(b);
    final label = pieces.length == 1
        ? 'Day ${dayIndex + 1} area'
        : 'Day ${dayIndex + 1} area (part ${i + 1} of ${pieces.length})';
    areas.add(PlannedMapArea(
      label: label,
      bounds: b,
      estimate: est,
      dayIndex: dayIndex,
    ));
  }
  return areas;
}

/// Haversine distance in kilometers between two coordinates.
double haversineKm(GeoPoint a, GeoPoint b) {
  const r = 6371.0;
  final dLat = (b.lat - a.lat) * math.pi / 180.0;
  final dLng = (b.lng - a.lng) * math.pi / 180.0;
  final lat1 = a.lat * math.pi / 180.0;
  final lat2 = b.lat * math.pi / 180.0;
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}
