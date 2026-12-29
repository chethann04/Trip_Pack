import 'package:drift/drift.dart';
import 'app_database.dart';
import 'trip_repository.dart';

/// Seeds the Chikmagalur Loop demo trip from the Liquid Glass prototype
/// when the local Drift database is empty so the user immediately sees
/// the full interactive map, timeline, pack, and group workflow.
Future<Trip> ensureInitialChikmagalurTrip(TripRepository repo) async {
  final existing = await (repo.db.select(repo.db.trips)
        ..where((t) => t.deletedAt.isNull()))
      .get();
  if (existing.isNotEmpty) return existing.first;

  final trip = await repo.createTrip(
    title: 'Chikmagalur Loop',
    startDate: '2026-12-30',
    endDate: '2026-12-31',
    dayStartTime: '06:30',
    ownerName: 'Lead Navigator',
  );

  final stops = [
    (
      day: 0,
      name: 'Hassan',
      lat: 13.0035,
      lng: 76.1003,
      category: '950 m | 5G Strong | 06:30',
      note: 'Group meetup, full fuel tank, verify everyone has TripPack v3 downloaded.',
      visited: true,
    ),
    (
      day: 0,
      name: 'Chikmagalur Town',
      lat: 13.3123,
      lng: 75.7709,
      category: 'Base Town | 4G Good | 08:15',
      note: 'Breakfast stop & final online sync before climbing into the forest corridor.',
      visited: true,
    ),
    (
      day: 0,
      name: 'Mullayanagiri Peak',
      lat: 13.3909,
      lng: 75.7214,
      category: '1,925 m | No Signal | 10:30',
      note: 'Highest peak in Karnataka. Sarpadhari trail & 464 stone steps — zero cellular reception on ridge.',
      visited: false,
    ),
    (
      day: 0,
      name: 'Baba Budangiri',
      lat: 13.4211,
      lng: 75.7607,
      category: '1,895 m | No Signal | 14:30',
      note: 'Dattagiri ridge road and shola forest viewpoints. Keep offline route active.',
      visited: false,
    ),
    (
      day: 1,
      name: 'Kemmangundi',
      lat: 13.5470,
      lng: 75.7580,
      category: '1,434 m | Weak / No Signal | 09:00',
      note: 'Misty hill station & forest loop return. Offline emergency pins stored locally.',
      visited: false,
    ),
  ];

  for (final s in stops) {
    final added = await repo.addStop(
      tripId: trip.id,
      dayIndex: s.day,
      name: s.name,
      lat: s.lat,
      lng: s.lng,
      category: s.category,
      note: s.note,
    );
    if (s.visited) {
      await (repo.db.update(repo.db.stops)..where((t) => t.id.equals(added.id)))
          .write(StopsCompanion(visitedAt: Value(DateTime.now().toUtc())));
    }
  }

  return trip;
}

/// Parses structured stop metadata packed in `category` (`elevation | signal | time`).
({String elevation, String signal, String time}) parseStopMeta(Stop stop) {
  final parts = stop.category.split('|').map((p) => p.trim()).toList();
  if (parts.length >= 3) {
    return (elevation: parts[0], signal: parts[1], time: parts[2]);
  }
  return (
    elevation: '1,200 m',
    signal: stop.category.isNotEmpty ? stop.category : 'No Signal',
    time: stop.dayIndex == 0 ? '10:30' : '09:00',
  );
}
