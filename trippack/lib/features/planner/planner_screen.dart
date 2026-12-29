import 'dart:convert';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../core/api/connectivity_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';
import '../../core/utils/timeline_calculator.dart';
import '../pack/maplibre_offline_service.dart';
import 'place_sheet.dart';

class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  int _selectedDay = 0;
  bool _showMap = false;
  bool _updatingRoute = false;
  MapLibreMapController? _mapController;

  int _dayCount(Trip trip) {
    final start = DateTime.tryParse(trip.startDate);
    final end = DateTime.tryParse(trip.endDate);
    if (start == null || end == null) return 1;
    final diff = end.difference(start).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  String _dateForDay(Trip trip, int dayIndex) {
    final start = DateTime.tryParse(trip.startDate) ?? DateTime.now();
    final d = start.add(Duration(days: dayIndex));
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  List<TimelineLegInput> _parseLegs(Route? route) {
    if (route == null) return const [];
    try {
      final list = jsonDecode(route.legsJson) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map((m) => TimelineLegInput(
                distanceMeters: (m['distance_m'] as num?)?.toDouble() ?? 0,
                durationSeconds: (m['duration_s'] as num?)?.toDouble() ?? 0,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _updateRoute(Trip trip, List<Stop> dayStops) async {
    final isOnline = ref.read(isOnlineProvider).value ?? true;
    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppConfig.offlineRouteMessage)),
      );
      return;
    }
    if (dayStops.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least 2 stops on this day to compute a route.')),
      );
      return;
    }

    setState(() => _updatingRoute = true);
    try {
      final route = await ref.read(onlineServicesProvider).computeRoute(
            dayStops.map((s) => {'lat': s.lat, 'lng': s.lng}).toList(),
          );
      final repo = ref.read(tripRepositoryProvider);
      await repo.saveRoute(
        tripId: trip.id,
        dayIndex: _selectedDay,
        planVersion: trip.planVersion,
        route: route,
      );
      await repo.rebuildMapAreasFromStops(
        tripId: trip.id,
        planVersion: trip.planVersion,
      );

      // Refresh weather for each stop on this day
      final dayDate = _dateForDay(trip, _selectedDay);
      final online = ref.read(onlineServicesProvider);
      for (final s in dayStops) {
        try {
          final forecast = await online.fetchWeather(
            lat: s.lat,
            lng: s.lng,
            date: dayDate,
          );
          await repo.saveWeather(stopId: s.id, date: dayDate, forecast: forecast);
        } catch (_) {
          // Non-fatal: individual weather failures do not block the route
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Route updated: ${formatDistanceKm(route.distanceM)} · ${formatDuration(route.durationS)}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingRoute = false);
    }
  }

  Future<void> _drawMapOverlay(List<Stop> dayStops, Route? route) async {
    final c = _mapController;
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
          // White outline underneath for sunlight readability (DESIGN.md)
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
        circleRadius: 7,
        circleColor: s.visitedAt != null
            ? '#4F6F64'
            : AppTokens.routeLineHexLight,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ));
    }
  }

  Future<void> _handleMapLongPress(LatLng coords, Trip trip) async {
    final nameController = TextEditingController(text: 'Map pin');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add stop here'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${coords.latitude.toStringAsFixed(4)}, ${coords.longitude.toStringAsFixed(4)}',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Stop name'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add to Day'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(tripRepositoryProvider).addStop(
            tripId: trip.id,
            dayIndex: _selectedDay,
            name: nameController.text.trim().isEmpty
                ? 'Map pin'
                : nameController.text.trim(),
            lat: coords.latitude,
            lng: coords.longitude,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripAsync = ref.watch(tripStreamProvider(widget.tripId));
    final stopsAsync = ref.watch(tripStopsProvider(widget.tripId));
    final routesAsync = ref.watch(tripRoutesProvider(widget.tripId));
    final isOnline = ref.watch(isOnlineProvider).value ?? true;

    return tripAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: StateMessage(icon: Icons.error_outline, title: 'Error', message: e.toString()),
      ),
      data: (trip) {
        if (trip == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const StateMessage(icon: Icons.search_off, title: 'Trip not found'),
          );
        }

        final days = _dayCount(trip);
        if (_selectedDay >= days) _selectedDay = days - 1;
        final allStops = stopsAsync.value ?? const [];
        final dayStops =
            allStops.where((s) => s.dayIndex == _selectedDay).toList();
        final routes = routesAsync.value ?? const [];
        final dayRoute = routes
            .where((r) => r.dayIndex == _selectedDay)
            .cast<Route?>()
            .firstOrNull;
        final routeOutdated =
            dayRoute != null && dayRoute.planVersion < trip.planVersion;
        final timeline = computeDayTimeline(
          dayDate: _dateForDay(trip, _selectedDay),
          dayStartTime: trip.dayStartTime,
          stops: dayStops
              .map((s) => TimelineStopInput(
                    id: s.id,
                    visitMinutes: s.visitMinutes,
                    skipped: s.skipped,
                  ))
              .toList(),
          legs: _parseLegs(dayRoute),
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(trip.title),
            actions: [
              IconButton(
                tooltip: _showMap ? 'Show list' : 'Show map',
                onPressed: () => setState(() => _showMap = !_showMap),
                icon: Icon(_showMap ? Icons.list_alt : Icons.map_outlined),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  switch (value) {
                    case 'review':
                      context.push('/trips/${trip.id}/review');
                    case 'pack':
                      context.push('/trips/${trip.id}/pack');
                    case 'travel':
                      context.push('/trips/${trip.id}/travel');
                    case 'nearby':
                      context.push('/trips/${trip.id}/nearby');
                    case 'share':
                      context.push('/trips/${trip.id}/share');
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'review', child: Text('Review plan')),
                  PopupMenuItem(value: 'pack', child: Text('Download pack')),
                  PopupMenuItem(value: 'travel', child: Text('Trip mode')),
                  PopupMenuItem(value: 'nearby', child: Text('Nearby places')),
                  PopupMenuItem(value: 'share', child: Text('Share & sync')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Status banner
              if (!isOnline || routeOutdated)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.s16,
                    0,
                    AppTokens.s16,
                    AppTokens.s8,
                  ),
                  child: Row(
                    children: [
                      if (!isOnline) const StatusChip(kind: PackStatusKind.offline),
                      if (!isOnline && routeOutdated)
                        const SizedBox(width: AppTokens.s8),
                      if (routeOutdated)
                        const Flexible(
                          child: StatusChip(kind: PackStatusKind.outdated),
                        ),
                    ],
                  ),
                ),
              // Day tabs
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16),
                  itemCount: days,
                  separatorBuilder: (_, _) => const SizedBox(width: AppTokens.s8),
                  itemBuilder: (context, i) => ChoiceChip(
                    label: Text('Day ${i + 1}'),
                    selected: _selectedDay == i,
                    onSelected: (_) => setState(() => _selectedDay = i),
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s8),
              // Summary bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        dayRoute == null
                            ? '${dayStops.length} stops · no route yet'
                            : '${dayStops.length} stops · ${formatDistanceKm(dayRoute.distanceM)} · ${formatDuration(dayRoute.durationS)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => context.push('/trips/${trip.id}/pack'),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Pack'),
                    ),
                    TextButton.icon(
                      onPressed: () => context.push('/trips/${trip.id}/travel'),
                      icon: const Icon(Icons.navigation_outlined, size: 18),
                      label: const Text('Go'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _showMap
                    ? Stack(
                        children: [
                          MapLibreMap(
                            styleString: AppConfig.openFreeMapStyleUrl,
                            initialCameraPosition: CameraPosition(
                              target: dayStops.isNotEmpty
                                  ? LatLng(dayStops.first.lat, dayStops.first.lng)
                                  : const LatLng(12.4244, 75.7382),
                              zoom: dayStops.isNotEmpty ? 11 : 7,
                            ),
                            onMapCreated: (c) async {
                              await MapLibreOfflineService.ensureConfigured();
                              _mapController = c;
                              await _drawMapOverlay(dayStops, dayRoute);
                            },
                            onStyleLoadedCallback: () =>
                                _drawMapOverlay(dayStops, dayRoute),
                            onMapLongClick: (_, latLng) =>
                                _handleMapLongPress(latLng, trip),
                          ),
                          Positioned(
                            bottom: AppTokens.s12,
                            left: AppTokens.s12,
                            right: AppTokens.s12,
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppTokens.s12,
                                  vertical: AppTokens.s8,
                                ),
                                child: Text(
                                  'Long-press anywhere on the map to add a stop (works offline).',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : dayStops.isEmpty
                        ? StateMessage(
                            icon: Icons.add_location_alt_outlined,
                            title: 'No stops for Day ${_selectedDay + 1}',
                            message:
                                'Add a place by search (online) or long-press the map (offline).',
                            actionLabel: 'Add place',
                            onAction: () => context.push(
                              '/trips/${trip.id}/add-place?day=$_selectedDay',
                            ),
                          )
                        : ReorderableListView.builder(
                            padding: const EdgeInsets.all(AppTokens.s16),
                            itemCount: dayStops.length,
                            onReorderItem: (oldIndex, newIndex) async {
                              final ids = dayStops.map((s) => s.id).toList();
                              final moved = ids.removeAt(oldIndex);
                              ids.insert(newIndex, moved);
                              await ref
                                  .read(tripRepositoryProvider)
                                  .reorderDayStops(trip.id, _selectedDay, ids);
                            },
                            itemBuilder: (context, i) {
                              final stop = dayStops[i];
                              final entry = i < timeline.length ? timeline[i] : null;
                              return Card(
                                key: ValueKey(stop.id),
                                margin: const EdgeInsets.only(bottom: AppTokens.s8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.14),
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  title: Text(stop.name),
                                  subtitle: Text(
                                    [
                                      if (entry != null)
                                        '${formatClockTime(entry.arrival)}–${formatClockTime(entry.departure)}',
                                      if (i > 0 && entry != null && entry.legDistanceMeters > 0)
                                        formatDistanceKm(entry.legDistanceMeters),
                                      '${stop.visitMinutes} min',
                                    ].join(' · '),
                                  ),
                                  trailing: const Icon(Icons.drag_handle),
                                  onTap: () => showPlaceSheet(
                                    context: context,
                                    stop: stop,
                                    dayCount: days,
                                    dayDate: _dateForDay(trip, _selectedDay),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.s16,
                    AppTokens.s8,
                    AppTokens.s16,
                    AppTokens.s16,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => context.push(
                            '/trips/${trip.id}/add-place?day=$_selectedDay',
                          ),
                          icon: const Icon(Icons.add_location_alt_outlined),
                          label: const Text('Add place'),
                        ),
                      ),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _updatingRoute
                              ? null
                              : () => _updateRoute(trip, dayStops),
                          icon: _updatingRoute
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.route_outlined),
                          label: const Text('Update route'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
