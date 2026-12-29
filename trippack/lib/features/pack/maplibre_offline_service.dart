import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/db/trip_repository.dart';

/// Manages MapLibre offline regions strictly following OpenFreeMap ToS:
/// - Unique User-Agent header via [setHttpHeaders]
/// - Max 4 parallel requests via [setOfflineMaxConcurrentRequests]
/// - Hard tile count limit via [setOfflineTileCountLimit]
/// - Every download is explicitly started by a user tap
class MapLibreOfflineService {
  MapLibreOfflineService._();

  static bool _configured = false;

  static Future<void> ensureConfigured() async {
    if (_configured || kIsWeb) return;
    try {
      await setHttpHeaders({'User-Agent': AppConfig.userAgent});
      await setOfflineMaxConcurrentRequests(
        maxRequests: AppConfig.maxParallelTileRequests,
        maxRequestsPerHost: AppConfig.maxParallelTileRequests,
      );
      await setOfflineTileCountLimit(AppConfig.maxAreaTiles);
      _configured = true;
    } catch (e) {
      debugPrint('MapLibre offline config warning: $e');
    }
  }

  /// Downloads a single user-initiated [area] and updates Drift progress.
  static Future<void> downloadArea({
    required TripRepository repo,
    required MapArea area,
    required int planVersion,
  }) async {
    if (kIsWeb) {
      await repo.updateMapAreaProgress(
        areaId: area.id,
        status: 'error',
        errorMessage: 'Offline map downloads are supported on Android.',
      );
      return;
    }

    if (area.estimatedTiles > AppConfig.maxAreaTiles ||
        area.estimatedMb > AppConfig.maxAreaEstimatedMb) {
      await repo.updateMapAreaProgress(
        areaId: area.id,
        status: 'error',
        errorMessage:
            'Area exceeds OpenFreeMap safety cap (${AppConfig.maxAreaTiles} tiles / ${AppConfig.maxAreaEstimatedMb.toInt()} MB).',
      );
      return;
    }

    await ensureConfigured();
    await repo.updateMapAreaProgress(
      areaId: area.id,
      status: 'downloading',
      progress: 0,
      errorMessage: null,
    );

    final def = OfflineRegionDefinition(
      bounds: LatLngBounds(
        southwest: LatLng(area.south, area.west),
        northeast: LatLng(area.north, area.east),
      ),
      mapStyleUrl: AppConfig.openFreeMapStyleUrl,
      minZoom: AppConfig.minOfflineZoom,
      maxZoom: AppConfig.maxOfflineZoom,
      includeIdeographs: false,
    );

    try {
      final region = await downloadOfflineRegion(
        def,
        metadata: {
          'area_id': area.id,
          'trip_id': area.tripId,
          'label': area.label,
          'route_version': planVersion,
        },
        onEvent: (DownloadRegionStatus status) async {
          if (status is InProgress) {
            await repo.updateMapAreaProgress(
              areaId: area.id,
              status: 'downloading',
              progress: (status.progress / 100.0).clamp(0.0, 1.0),
            );
          } else if (status is Success) {
            await repo.updateMapAreaProgress(
              areaId: area.id,
              status: 'complete',
              progress: 1.0,
              routeVersion: planVersion,
              errorMessage: null,
            );
          } else if (status is Error) {
            await repo.updateMapAreaProgress(
              areaId: area.id,
              status: 'error',
              errorMessage: status.cause.message ?? 'Download failed. Retry when online.',
            );
          }
        },
      );

      await repo.updateMapAreaProgress(
        areaId: area.id,
        status: 'downloading',
        regionId: region.id,
      );
    } catch (e) {
      await repo.updateMapAreaProgress(
        areaId: area.id,
        status: 'error',
        errorMessage: e.toString(),
      );
    }
  }

  /// Phase 0 spike helper: download a small fixed test area centered on [center].
  static Future<OfflineRegion> downloadSpikeArea({
    required LatLng center,
    required Function(DownloadRegionStatus status) onEvent,
  }) async {
    await ensureConfigured();
    final def = OfflineRegionDefinition(
      bounds: LatLngBounds(
        southwest: LatLng(center.latitude - 0.03, center.longitude - 0.03),
        northeast: LatLng(center.latitude + 0.03, center.longitude + 0.03),
      ),
      mapStyleUrl: AppConfig.openFreeMapStyleUrl,
      minZoom: 0,
      maxZoom: 14,
      includeIdeographs: false,
    );
    return downloadOfflineRegion(
      def,
      metadata: {'spike': true, 'label': 'Phase 0 spike area'},
      onEvent: onEvent,
    );
  }
}
