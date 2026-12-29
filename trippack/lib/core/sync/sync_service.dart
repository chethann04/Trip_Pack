import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../db/app_database.dart';
import '../utils/crash_logger.dart';
import '../utils/sync_conflict.dart';

class SyncResult {
  const SyncResult({
    required this.pushed,
    required this.pulled,
    this.error,
  });

  final int pushed;
  final int pulled;
  final String? error;
}

/// Offline-first outbox sync service talking to the TripPack Neon API server.
/// Writes always happen in Drift first; sync runs only when online.
class SyncService {
  SyncService(this.db, {http.Client? client}) : _client = client ?? http.Client();

  final AppDatabase db;
  final http.Client _client;

  Uri _uri(String path) => Uri.parse('${AppConfig.apiBaseUrl}$path');

  /// Pushes pending outbox items and pulls newer stops for a trip from Neon API.
  Future<SyncResult> syncTrip(String tripId) async {
    if (!AppConfig.hasApiConfig) {
      return const SyncResult(
        pushed: 0,
        pulled: 0,
        error: 'Neon API URL not configured (pass --dart-define=API_BASE_URL=...).',
      );
    }

    var pushed = 0;
    var pulled = 0;

    try {
      // 1. Push pending outbox items for this trip
      final pending = await (db.select(db.outboxItems)
            ..where((o) => o.tripId.equals(tripId) & o.synced.equals(false))
            ..orderBy([(o) => OrderingTerm.asc(o.seq)]))
          .get();

      for (final item in pending) {
        try {
          final payload = jsonDecode(item.payloadJson) as Map<String, dynamic>;
          bool ok = false;

          if (item.entityType == 'trip') {
            if (item.operation == 'delete') {
              final res = await _client
                  .delete(_uri('/trips/${item.entityId}'))
                  .timeout(const Duration(seconds: 10));
              ok = res.statusCode >= 200 && res.statusCode < 300;
            } else {
              final res = await _client
                  .post(
                    _uri('/trips'),
                    headers: {'Content-Type': 'application/json'},
                    body: jsonEncode(payload),
                  )
                  .timeout(const Duration(seconds: 10));
              ok = res.statusCode >= 200 && res.statusCode < 300;
            }
          } else {
            // Other entities are queued locally until their Neon API routes are deployed
            ok = false;
          }

          if (ok) {
            await (db.update(db.outboxItems)..where((o) => o.seq.equals(item.seq)))
                .write(OutboxItemsCompanion(
              synced: const Value(true),
              attempts: Value(item.attempts + 1),
            ));
            pushed++;
          } else {
            await (db.update(db.outboxItems)..where((o) => o.seq.equals(item.seq)))
                .write(OutboxItemsCompanion(attempts: Value(item.attempts + 1)));
          }
        } catch (e, st) {
          CrashLogger.record(e, st, context: 'outbox_push_${item.entityType}');
          await (db.update(db.outboxItems)..where((o) => o.seq.equals(item.seq)))
              .write(OutboxItemsCompanion(attempts: Value(item.attempts + 1)));
        }
      }

      // 2. Pull remote stops and apply newest-server-received-wins merge
      final res = await _client
          .get(_uri('/trips/$tripId/stops'))
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final remoteStops = (data['stops'] as List?) ?? const [];

        for (final row in remoteStops) {
          final map = row as Map<String, dynamic>;
          final id = map['id'].toString();
          final remoteUpdated =
              DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
                  DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
          final remoteDeleted = map['deleted_at'] != null
              ? DateTime.tryParse(map['deleted_at'].toString())
              : null;

          final local = await (db.select(db.stops)..where((s) => s.id.equals(id)))
              .getSingleOrNull();
          final apply = shouldApplyRemote(
            local == null
                ? null
                : SyncVersionedRecord(
                    id: local.id,
                    updatedAt: local.updatedAt,
                    deletedAt: local.deletedAt,
                  ),
            SyncVersionedRecord(
              id: id,
              updatedAt: remoteUpdated,
              deletedAt: remoteDeleted,
            ),
          );

          if (apply) {
            await db.into(db.stops).insertOnConflictUpdate(
                  StopsCompanion.insert(
                    id: id,
                    tripId: tripId,
                    dayIndex: (map['day_index'] as num).toInt(),
                    position: (map['position'] as num).toDouble(),
                    name: map['name'].toString(),
                    lat: (map['lat'] as num).toDouble(),
                    lng: (map['lng'] as num).toDouble(),
                    category: Value(map['category']?.toString() ?? 'place'),
                    visitMinutes:
                        Value((map['visit_minutes'] as num?)?.toInt() ?? 45),
                    note: Value(map['note']?.toString() ?? ''),
                    visitedAt: Value(map['visited_at'] != null
                        ? DateTime.tryParse(map['visited_at'].toString())
                        : null),
                    skipped: Value(map['skipped'] == true),
                    osmId: Value(map['osm_id']?.toString()),
                    updatedAt: remoteUpdated,
                    deletedAt: Value(remoteDeleted),
                  ),
                );
            pulled++;
          }
        }
      }

      return SyncResult(pushed: pushed, pulled: pulled);
    } catch (e, st) {
      CrashLogger.record(e, st, context: 'sync_trip');
      return SyncResult(
        pushed: pushed,
        pulled: pulled,
        error: 'Could not reach Neon API (${AppConfig.apiBaseUrl}). Start the backend with `npm start` or check your network.',
      );
    }
  }

  /// Looks up a shared trip by invite code via the Neon API server.
  Future<Trip?> joinTripByCode({
    required String code,
    String displayName = 'Friend',
  }) async {
    final normalized = code.trim().toUpperCase();
    final res = await _client
        .get(_uri('/trips'))
        .timeout(const Duration(seconds: 10));

    if (res.statusCode != 200) {
      throw Exception('Could not reach Neon API (${AppConfig.apiBaseUrl}).');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final trips = ((data['trips'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>();
    final match = trips
        .where((t) => (t['invite_code']?.toString().toUpperCase() ?? '') == normalized)
        .firstOrNull;

    if (match == null) {
      throw Exception('No trip found for invite code $normalized.');
    }

    final now = DateTime.now().toUtc();
    final id = match['id'].toString();
    await db.into(db.trips).insertOnConflictUpdate(
          TripsCompanion.insert(
            id: id,
            title: match['title'].toString(),
            startDate: match['start_date'].toString(),
            endDate: match['end_date'].toString(),
            ownerId: Value(match['owner_id']?.toString() ?? 'remote'),
            inviteCode: match['invite_code'].toString(),
            planVersion: Value((match['plan_version'] as num?)?.toInt() ?? 1),
            dayStartTime: Value(match['day_start_time']?.toString() ?? '09:00'),
            finalised: Value(match['finalised'] == true),
            updatedAt:
                DateTime.tryParse(match['updated_at']?.toString() ?? '') ?? now,
          ),
        );
    await syncTrip(id);
    return (db.select(db.trips)..where((t) => t.id.equals(id))).getSingleOrNull();
  }
}
