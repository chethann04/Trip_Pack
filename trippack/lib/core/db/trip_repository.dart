import 'dart:convert';
import 'dart:math' as math;
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../api/online_services.dart';
import '../utils/tile_estimator.dart';
import 'app_database.dart';

const _uuid = Uuid();

String generateInviteCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rng = math.Random.secure();
  return List.generate(8, (_) => chars[rng.nextInt(chars.length)]).join();
}

/// Repository sitting over Drift. UI always reads from Drift streams through here.
class TripRepository {
  TripRepository(this.db);

  final AppDatabase db;

  // --- Trips ---

  Stream<List<Trip>> watchTrips() {
    final q = db.select(db.trips)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return q.watch();
  }

  Stream<Trip?> watchTrip(String tripId) {
    final q = db.select(db.trips)
      ..where((t) => t.id.equals(tripId) & t.deletedAt.isNull());
    return q.watchSingleOrNull();
  }

  Future<Trip?> getTrip(String tripId) {
    final q = db.select(db.trips)
      ..where((t) => t.id.equals(tripId) & t.deletedAt.isNull());
    return q.getSingleOrNull();
  }

  Future<Trip> createTrip({
    required String title,
    required String startDate,
    required String endDate,
    String dayStartTime = '09:00',
    String ownerId = 'local',
    String ownerName = 'You',
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final code = generateInviteCode();

    final companion = TripsCompanion.insert(
      id: id,
      title: title.trim(),
      startDate: startDate,
      endDate: endDate,
      ownerId: Value(ownerId),
      inviteCode: code,
      dayStartTime: Value(dayStartTime),
      updatedAt: now,
    );

    await db.transaction(() async {
      await db.into(db.trips).insert(companion);
      await db.into(db.members).insert(MembersCompanion.insert(
            tripId: id,
            userId: ownerId,
            displayName: ownerName,
            role: const Value('owner'),
            updatedAt: now,
          ));
      await _enqueue(
        entityType: 'trip',
        entityId: id,
        tripId: id,
        operation: 'upsert',
        payload: {
          'id': id,
          'title': title.trim(),
          'start_date': startDate,
          'end_date': endDate,
          'owner_id': ownerId,
          'invite_code': code,
          'plan_version': 1,
          'day_start_time': dayStartTime,
          'finalised': false,
          'updated_at': now.toIso8601String(),
        },
      );
    });

    return (await getTrip(id))!;
  }

  Future<void> updateTrip({
    required String tripId,
    String? title,
    String? startDate,
    String? endDate,
    String? dayStartTime,
    bool? finalised,
  }) async {
    final existing = await getTrip(tripId);
    if (existing == null) return;
    final now = DateTime.now().toUtc();

    await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(
        title: title != null ? Value(title.trim()) : const Value.absent(),
        startDate: startDate != null ? Value(startDate) : const Value.absent(),
        endDate: endDate != null ? Value(endDate) : const Value.absent(),
        dayStartTime:
            dayStartTime != null ? Value(dayStartTime) : const Value.absent(),
        finalised: finalised != null ? Value(finalised) : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
    await _enqueue(
      entityType: 'trip',
      entityId: tripId,
      tripId: tripId,
      operation: 'upsert',
      payload: {
        'id': tripId,
        'title': title?.trim() ?? existing.title,
        'start_date': startDate ?? existing.startDate,
        'end_date': endDate ?? existing.endDate,
        'day_start_time': dayStartTime ?? existing.dayStartTime,
        'finalised': finalised ?? existing.finalised,
        'plan_version': existing.planVersion,
        'updated_at': now.toIso8601String(),
      },
    );
  }

  Future<void> deleteTrip(String tripId) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    await _enqueue(
      entityType: 'trip',
      entityId: tripId,
      tripId: tripId,
      operation: 'delete',
      payload: {'id': tripId, 'deleted_at': now.toIso8601String()},
    );
  }

  Future<void> regenerateInviteCode(String tripId) async {
    final now = DateTime.now().toUtc();
    final newCode = generateInviteCode();
    await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(
        inviteCode: Value(newCode),
        inviteRevoked: const Value(false),
        updatedAt: Value(now),
      ),
    );
  }

  // --- Members ---

  Stream<List<Member>> watchMembers(String tripId) {
    final q = db.select(db.members)
      ..where((m) => m.tripId.equals(tripId) & m.deletedAt.isNull());
    return q.watch();
  }

  // --- Stops ---

  Stream<List<Stop>> watchTripStops(String tripId) {
    final q = db.select(db.stops)
      ..where((s) => s.tripId.equals(tripId) & s.deletedAt.isNull())
      ..orderBy([
        (s) => OrderingTerm.asc(s.dayIndex),
        (s) => OrderingTerm.asc(s.position),
      ]);
    return q.watch();
  }

  Stream<List<Stop>> watchDayStops(String tripId, int dayIndex) {
    final q = db.select(db.stops)
      ..where((s) =>
          s.tripId.equals(tripId) &
          s.dayIndex.equals(dayIndex) &
          s.deletedAt.isNull())
      ..orderBy([(s) => OrderingTerm.asc(s.position)]);
    return q.watch();
  }

  Future<List<Stop>> getDayStops(String tripId, int dayIndex) {
    final q = db.select(db.stops)
      ..where((s) =>
          s.tripId.equals(tripId) &
          s.dayIndex.equals(dayIndex) &
          s.deletedAt.isNull())
      ..orderBy([(s) => OrderingTerm.asc(s.position)]);
    return q.get();
  }

  Future<Stop> addStop({
    required String tripId,
    required int dayIndex,
    required String name,
    required double lat,
    required double lng,
    String category = 'place',
    int visitMinutes = 45,
    String note = '',
    String? osmId,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final existing = await getDayStops(tripId, dayIndex);
    final nextPos = existing.isEmpty ? 1000.0 : existing.last.position + 1000.0;

    final companion = StopsCompanion.insert(
      id: id,
      tripId: tripId,
      dayIndex: dayIndex,
      position: nextPos,
      name: name.trim(),
      lat: lat,
      lng: lng,
      category: Value(category),
      visitMinutes: Value(visitMinutes),
      note: Value(note),
      osmId: Value(osmId),
      updatedAt: now,
    );

    await db.transaction(() async {
      await db.into(db.stops).insert(companion);
      await _bumpPlanVersion(tripId, now);
      await _enqueue(
        entityType: 'stop',
        entityId: id,
        tripId: tripId,
        operation: 'upsert',
        payload: {
          'id': id,
          'trip_id': tripId,
          'day_index': dayIndex,
          'position': nextPos,
          'name': name.trim(),
          'lat': lat,
          'lng': lng,
          'category': category,
          'visit_minutes': visitMinutes,
          'note': note,
          'osm_id': osmId,
          'updated_at': now.toIso8601String(),
        },
      );
    });

    return (await (db.select(db.stops)..where((s) => s.id.equals(id)))
        .getSingle());
  }

  /// Inserts a stop into a trip as `start`, `intermediate` (between start & end),
  /// or `end`, keeping positions cleanly normalized.
  Future<Stop> insertStopAtPlacement({
    required String tripId,
    required int dayIndex,
    required String name,
    required double lat,
    required double lng,
    required String placement, // 'start' | 'intermediate' | 'end'
    String category = 'place',
    int visitMinutes = 45,
    String note = '',
    String? osmId,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final existing = await getDayStops(tripId, dayIndex);

    double position;
    if (existing.isEmpty) {
      position = 1000.0;
    } else if (placement == 'start') {
      position = existing.first.position - 1000.0;
    } else if (placement == 'intermediate' && existing.length >= 2) {
      // Insert just before the final (End) stop so Start stays first & End stays last.
      final beforeEnd = existing[existing.length - 2];
      final endStop = existing.last;
      position = (beforeEnd.position + endStop.position) / 2.0;
    } else {
      position = existing.last.position + 1000.0;
    }

    final companion = StopsCompanion.insert(
      id: id,
      tripId: tripId,
      dayIndex: dayIndex,
      position: position,
      name: name.trim(),
      lat: lat,
      lng: lng,
      category: Value(category),
      visitMinutes: Value(visitMinutes),
      note: Value(note),
      osmId: Value(osmId),
      updatedAt: now,
    );

    await db.transaction(() async {
      await db.into(db.stops).insert(companion);
      await _bumpPlanVersion(tripId, now);
      await _enqueue(
        entityType: 'stop',
        entityId: id,
        tripId: tripId,
        operation: 'upsert',
        payload: {
          'id': id,
          'trip_id': tripId,
          'day_index': dayIndex,
          'position': position,
          'name': name.trim(),
          'lat': lat,
          'lng': lng,
          'category': category,
          'visit_minutes': visitMinutes,
          'note': note,
          'osm_id': osmId,
          'updated_at': now.toIso8601String(),
        },
      );
    });

    return (await (db.select(db.stops)..where((s) => s.id.equals(id)))
        .getSingle());
  }

  Future<void> updateStop({
    required String stopId,
    String? name,
    String? category,
    int? visitMinutes,
    String? note,
    int? dayIndex,
    double? lat,
    double? lng,
    DateTime? visitedAt,
    bool clearVisitedAt = false,
    bool? skipped,
  }) async {
    final existing = await (db.select(db.stops)
          ..where((s) => s.id.equals(stopId)))
        .getSingleOrNull();
    if (existing == null) return;

    final now = DateTime.now().toUtc();
    final routeChanged = (dayIndex != null && dayIndex != existing.dayIndex) ||
        (lat != null && lat != existing.lat) ||
        (lng != null && lng != existing.lng);

    await db.transaction(() async {
      await (db.update(db.stops)..where((s) => s.id.equals(stopId))).write(
        StopsCompanion(
          name: name != null ? Value(name.trim()) : const Value.absent(),
          category: category != null ? Value(category) : const Value.absent(),
          visitMinutes:
              visitMinutes != null ? Value(visitMinutes) : const Value.absent(),
          note: note != null ? Value(note) : const Value.absent(),
          dayIndex: dayIndex != null ? Value(dayIndex) : const Value.absent(),
          lat: lat != null ? Value(lat) : const Value.absent(),
          lng: lng != null ? Value(lng) : const Value.absent(),
          visitedAt: clearVisitedAt
              ? const Value(null)
              : (visitedAt != null ? Value(visitedAt) : const Value.absent()),
          skipped: skipped != null ? Value(skipped) : const Value.absent(),
          updatedAt: Value(now),
        ),
      );
      if (routeChanged) {
        await _bumpPlanVersion(existing.tripId, now);
      }
      await _enqueue(
        entityType: 'stop',
        entityId: stopId,
        tripId: existing.tripId,
        operation: 'upsert',
        payload: {
          'id': stopId,
          'trip_id': existing.tripId,
          'day_index': dayIndex ?? existing.dayIndex,
          'position': existing.position,
          'name': name?.trim() ?? existing.name,
          'lat': lat ?? existing.lat,
          'lng': lng ?? existing.lng,
          'category': category ?? existing.category,
          'visit_minutes': visitMinutes ?? existing.visitMinutes,
          'note': note ?? existing.note,
          'visited_at': clearVisitedAt
              ? null
              : (visitedAt ?? existing.visitedAt)?.toIso8601String(),
          'skipped': skipped ?? existing.skipped,
          'updated_at': now.toIso8601String(),
        },
      );
    });
  }

  Future<void> deleteStop(String stopId) async {
    final existing = await (db.select(db.stops)
          ..where((s) => s.id.equals(stopId)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();

    await db.transaction(() async {
      await (db.update(db.stops)..where((s) => s.id.equals(stopId))).write(
        StopsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await _bumpPlanVersion(existing.tripId, now);
      await _enqueue(
        entityType: 'stop',
        entityId: stopId,
        tripId: existing.tripId,
        operation: 'delete',
        payload: {
          'id': stopId,
          'trip_id': existing.tripId,
          'deleted_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
      );
    });
  }

  Future<void> reorderDayStops(
    String tripId,
    int dayIndex,
    List<String> orderedIds,
  ) async {
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        final pos = (i + 1) * 1000.0;
        await (db.update(db.stops)..where((s) => s.id.equals(orderedIds[i])))
            .write(StopsCompanion(position: Value(pos), updatedAt: Value(now)));
      }
      await _bumpPlanVersion(tripId, now);
    });
  }

  Future<void> _bumpPlanVersion(String tripId, DateTime now) async {
    final trip = await getTrip(tripId);
    if (trip == null) return;
    await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(
        planVersion: Value(trip.planVersion + 1),
        updatedAt: Value(now),
      ),
    );
  }

  // --- Routes ---

  Stream<List<Route>> watchTripRoutes(String tripId) {
    final q = db.select(db.routes)
      ..where((r) => r.tripId.equals(tripId) & r.deletedAt.isNull());
    return q.watch();
  }

  Stream<Route?> watchDayRoute(String tripId, int dayIndex) {
    final q = db.select(db.routes)
      ..where((r) =>
          r.tripId.equals(tripId) &
          r.dayIndex.equals(dayIndex) &
          r.deletedAt.isNull());
    return q.watchSingleOrNull();
  }

  Future<void> saveRoute({
    required String tripId,
    required int dayIndex,
    required int planVersion,
    required ComputedRoute route,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.routes).insertOnConflictUpdate(
          RoutesCompanion.insert(
            tripId: tripId,
            dayIndex: dayIndex,
            planVersion: planVersion,
            polylineJson: jsonEncode(route.polyline),
            legsJson: jsonEncode(route.legs.map((l) => l.toJson()).toList()),
            distanceM: Value(route.distanceM),
            durationS: Value(route.durationS),
            fetchedAt: route.fetchedAt,
            updatedAt: now,
          ),
        );
  }

  // --- Weather ---

  Stream<List<Weather>> watchTripWeather(List<String> stopIds) {
    if (stopIds.isEmpty) return Stream.value(const []);
    final q = db.select(db.weathers)
      ..where((w) => w.stopId.isIn(stopIds) & w.deletedAt.isNull());
    return q.watch();
  }

  Future<void> saveWeather({
    required String stopId,
    required String date,
    required WeatherForecast forecast,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.weathers).insertOnConflictUpdate(
          WeathersCompanion.insert(
            stopId: stopId,
            date: date,
            forecastJson: jsonEncode(forecast.toJson()),
            fetchedAt: forecast.fetchedAt ?? now,
            updatedAt: now,
          ),
        );
  }

  // --- Map Areas (device only) ---

  Stream<List<MapArea>> watchMapAreas(String tripId) {
    final q = db.select(db.mapAreas)
      ..where((m) => m.tripId.equals(tripId))
      ..orderBy([(m) => OrderingTerm.asc(m.dayIndex)]);
    return q.watch();
  }

  Future<void> rebuildMapAreasFromStops({
    required String tripId,
    required int planVersion,
  }) async {
    final allStops = await (db.select(db.stops)
          ..where((s) => s.tripId.equals(tripId) & s.deletedAt.isNull()))
        .get();
    final routes = await (db.select(db.routes)
          ..where((r) => r.tripId.equals(tripId) & r.deletedAt.isNull()))
        .get();

    final stopsByDay = <int, List<GeoPoint>>{};
    for (final s in allStops) {
      stopsByDay.putIfAbsent(s.dayIndex, () => []).add(GeoPoint(s.lat, s.lng));
    }

    // Use route polyline points when available for tighter corridors
    for (final r in routes) {
      try {
        final raw = jsonDecode(r.polylineJson) as List;
        final pts = raw
            .whereType<List>()
            .map((p) => GeoPoint((p[0] as num).toDouble(), (p[1] as num).toDouble()))
            .toList();
        if (pts.isNotEmpty) {
          stopsByDay[r.dayIndex] = pts;
        }
      } catch (_) {
        // Fallback to stop points
      }
    }

    final existingAreas = await (db.select(db.mapAreas)
          ..where((m) => m.tripId.equals(tripId)))
        .get();
    final existingByLabel = {for (final a in existingAreas) a.label: a};

    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      final keepIds = <String>{};
      for (final entry in stopsByDay.entries) {
        final planned = buildDayMapAreas(dayIndex: entry.key, points: entry.value);
        for (final p in planned) {
          final prev = existingByLabel[p.label];
          final id = prev?.id ?? _uuid.v4();
          keepIds.add(id);
          await db.into(db.mapAreas).insertOnConflictUpdate(
                MapAreasCompanion.insert(
                  id: id,
                  tripId: tripId,
                  dayIndex: p.dayIndex,
                  label: p.label,
                  south: p.bounds.south,
                  west: p.bounds.west,
                  north: p.bounds.north,
                  east: p.bounds.east,
                  regionId: Value(prev?.regionId),
                  status: Value(prev?.status ?? 'not_downloaded'),
                  bytes: Value(prev?.bytes ?? 0),
                  estimatedTiles: Value(p.estimate.tileCount),
                  estimatedMb: Value(p.estimate.estimatedMb),
                  progress: Value(prev?.progress ?? 0),
                  routeVersion: Value(prev?.routeVersion ?? 0),
                  updatedAt: now,
                ),
              );
        }
      }

      // Remove obsolete areas no longer needed
      for (final old in existingAreas) {
        if (!keepIds.contains(old.id) && old.status != 'complete') {
          await (db.delete(db.mapAreas)..where((m) => m.id.equals(old.id)))
              .go();
        }
      }
    });
  }

  Future<void> updateMapAreaProgress({
    required String areaId,
    required String status,
    int? regionId,
    double? progress,
    int? bytes,
    int? routeVersion,
    String? errorMessage,
  }) async {
    await (db.update(db.mapAreas)..where((m) => m.id.equals(areaId))).write(
      MapAreasCompanion(
        status: Value(status),
        regionId: regionId != null ? Value(regionId) : const Value.absent(),
        progress: progress != null ? Value(progress) : const Value.absent(),
        bytes: bytes != null ? Value(bytes) : const Value.absent(),
        routeVersion:
            routeVersion != null ? Value(routeVersion) : const Value.absent(),
        errorMessage: Value(errorMessage),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> _enqueue({
    required String entityType,
    required String entityId,
    required String tripId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    await db.into(db.outboxItems).insert(
          OutboxItemsCompanion.insert(
            entityType: entityType,
            entityId: entityId,
            tripId: tripId,
            operation: operation,
            payloadJson: jsonEncode(payload),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  Stream<int> watchPendingOutboxCount() {
    final q = db.select(db.outboxItems)..where((o) => o.synced.equals(false));
    return q.watch().map((rows) => rows.length);
  }
}
