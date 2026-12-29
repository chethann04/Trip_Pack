import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';
import '../../core/utils/tile_estimator.dart';
import '../../core/utils/timeline_calculator.dart';
import '../pack/maplibre_offline_service.dart';

class TripModeScreen extends ConsumerStatefulWidget {
  const TripModeScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<TripModeScreen> createState() => _TripModeScreenState();
}

class _TripModeScreenState extends ConsumerState<TripModeScreen> {
  int _dayIndex = 0;
  Position? _position;
  StreamSubscription<Position>? _posSub;
  MapLibreMapController? _controller;
  bool _showDirections = false;

  @override
  void initState() {
    super.initState();
    _startGps();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    super.dispose();
  }

  Future<void> _startGps() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }

      // Throttled GPS updates (no background tracking in MVP)
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
        ),
      ).listen((pos) {
        if (mounted) setState(() => _position = pos);
      });
    } catch (_) {
      // GPS unavailable or denied — map & stops still work offline
    }
  }

  Future<void> _drawOverlay(List<Stop> dayStops, Route? route) async {
    final c = _controller;
    if (c == null) return;
    await c.clearLines();
    await c.clearCircles();

    if (route != null) {
      try {
        final raw = jsonDecode(route.polylineJson) as List;
        final pts = raw
            .whereType<List>()
            .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
            .toList();
        if (pts.length >= 2) {
          await c.addLine(LineOptions(
            geometry: pts,
            lineColor: AppTokens.routeOutlineHex,
            lineWidth: AppTokens.routeLineWidth + 3,
          ));
          await c.addLine(LineOptions(
            geometry: pts,
            lineColor: AppTokens.routeLineHexLight,
            lineWidth: AppTokens.routeLineWidth,
          ));
        }
      } catch (_) {}
    }

    for (final s in dayStops) {
      await c.addCircle(CircleOptions(
        geometry: LatLng(s.lat, s.lng),
        circleRadius: 8,
        circleColor: s.visitedAt != null
            ? '#4F6F64'
            : s.skipped
                ? '#5F6865'
                : AppTokens.routeLineHexLight,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ));
    }
  }

  List<Map<String, dynamic>> _parseSteps(Route? route) {
    if (route == null) return const [];
    final out = <Map<String, dynamic>>[];
    try {
      final legs = jsonDecode(route.legsJson) as List;
      for (final leg in legs.whereType<Map<String, dynamic>>()) {
        final steps = (leg['steps'] as List?) ?? const [];
        for (final st in steps.whereType<Map<String, dynamic>>()) {
          out.add(st);
        }
      }
    } catch (_) {}
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripStreamProvider(widget.tripId)).value;
    final allStops = ref.watch(tripStopsProvider(widget.tripId)).value ?? const [];
    final routes = ref.watch(tripRoutesProvider(widget.tripId)).value ?? const [];

    final dayStops = allStops.where((s) => s.dayIndex == _dayIndex).toList();
    final dayRoute = routes
        .where((r) => r.dayIndex == _dayIndex)
        .cast<Route?>()
        .firstOrNull;
    final nextStop = dayStops
        .where((s) => s.visitedAt == null && !s.skipped)
        .cast<Stop?>()
        .firstOrNull;
    final steps = _parseSteps(dayRoute);

    String distLabel = '';
    if (_position != null && nextStop != null) {
      final km = haversineKm(
        GeoPoint(_position!.latitude, _position!.longitude),
        GeoPoint(nextStop.lat, nextStop.lng),
      );
      distLabel = '${km.toStringAsFixed(1)} km away';
    } else if (dayRoute != null) {
      distLabel = '${formatDistanceKm(dayRoute.distanceM)} total route';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(trip?.title ?? 'Trip mode'),
        actions: [
          TextButton(
            onPressed: () => setState(() => _showDirections = !_showDirections),
            child: Text(_showDirections ? 'Map' : 'Directions'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _showDirections
                ? (steps.isEmpty
                    ? const StateMessage(
                        icon: Icons.directions_outlined,
                        title: 'No turn-by-turn directions saved',
                        message:
                            'Update the route while online to save offline directions.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppTokens.s16),
                        itemCount: steps.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final st = steps[i];
                          final dist = (st['distance_m'] as num?)?.toDouble() ?? 0;
                          return ListTile(
                            leading: CircleAvatar(
                              radius: 14,
                              child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                            ),
                            title: Text(st['instruction']?.toString() ?? 'Continue'),
                            subtitle: Text(formatDistanceKm(dist)),
                          );
                        },
                      ))
                : MapLibreMap(
                    styleString: AppConfig.openFreeMapStyleUrl,
                    myLocationEnabled: true,
                    myLocationTrackingMode: MyLocationTrackingMode.tracking,
                    initialCameraPosition: CameraPosition(
                      target: nextStop != null
                          ? LatLng(nextStop.lat, nextStop.lng)
                          : (dayStops.isNotEmpty
                              ? LatLng(dayStops.first.lat, dayStops.first.lng)
                              : const LatLng(12.4244, 75.7382)),
                      zoom: 12,
                    ),
                    onMapCreated: (c) async {
                      await MapLibreOfflineService.ensureConfigured();
                      _controller = c;
                      await _drawOverlay(dayStops, dayRoute);
                    },
                    onStyleLoadedCallback: () => _drawOverlay(dayStops, dayRoute),
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppTokens.s16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: context.appColors.textMuted.withValues(alpha: 0.2),
                  ),
                ),
              ),
              child: nextStop == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          dayStops.isEmpty
                              ? 'No stops for Day ${_dayIndex + 1}'
                              : 'All stops done for Day ${_dayIndex + 1} ✓',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppTokens.s8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_dayIndex > 0)
                              OutlinedButton(
                                onPressed: () => setState(() => _dayIndex--),
                                child: const Text('Previous day'),
                              ),
                            const SizedBox(width: AppTokens.s12),
                            FilledButton(
                              onPressed: () => setState(() => _dayIndex++),
                              child: const Text('Next day'),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Next stop · Day ${_dayIndex + 1}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: AppTokens.s4),
                        Text(
                          nextStop.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (distLabel.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            distLabel,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: AppTokens.s12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => ref
                                    .read(tripRepositoryProvider)
                                    .updateStop(
                                      stopId: nextStop.id,
                                      visitedAt: DateTime.now().toUtc(),
                                    ),
                                icon: const Icon(Icons.check),
                                label: const Text('Visited'),
                              ),
                            ),
                            const SizedBox(width: AppTokens.s12),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => ref
                                    .read(tripRepositoryProvider)
                                    .updateStop(
                                      stopId: nextStop.id,
                                      skipped: true,
                                    ),
                                icon: const Icon(Icons.skip_next),
                                label: const Text('Skip'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
