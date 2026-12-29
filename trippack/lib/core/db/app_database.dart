import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Trips table (UUID id, soft delete via deletedAt, planVersion bumped on stop changes).
class Trips extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get startDate => text()(); // yyyy-MM-dd
  TextColumn get endDate => text()(); // yyyy-MM-dd
  TextColumn get ownerId => text().withDefault(const Constant('local'))();
  TextColumn get inviteCode => text()();
  BoolColumn get inviteRevoked => boolean().withDefault(const Constant(false))();
  IntColumn get planVersion => integer().withDefault(const Constant(1))();
  TextColumn get dayStartTime => text().withDefault(const Constant('09:00'))();
  BoolColumn get finalised => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Members table (per trip).
class Members extends Table {
  TextColumn get tripId => text()();
  TextColumn get userId => text()();
  TextColumn get displayName => text()();
  TextColumn get role => text().withDefault(const Constant('member'))();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {tripId, userId};
}

/// Stops table (fractional position for cheap reordering).
class Stops extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text()();
  IntColumn get dayIndex => integer()();
  RealColumn get position => real()();
  TextColumn get name => text()();
  RealColumn get lat => real()();
  RealColumn get lng => real()();
  TextColumn get category => text().withDefault(const Constant('place'))();
  IntColumn get visitMinutes => integer().withDefault(const Constant(45))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get visitedAt => dateTime().nullable()();
  BoolColumn get skipped => boolean().withDefault(const Constant(false))();
  TextColumn get osmId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached driving route per trip and day.
class Routes extends Table {
  TextColumn get tripId => text()();
  IntColumn get dayIndex => integer()();
  IntColumn get planVersion => integer()();
  TextColumn get polylineJson => text()(); // JSON list of [lat, lng]
  TextColumn get legsJson => text()(); // JSON list of {distance_m, duration_s, steps}
  RealColumn get distanceM => real().withDefault(const Constant(0))();
  RealColumn get durationS => real().withDefault(const Constant(0))();
  DateTimeColumn get fetchedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {tripId, dayIndex};
}

/// Weather forecast per stop and date.
class Weathers extends Table {
  TextColumn get stopId => text()();
  TextColumn get date => text()(); // yyyy-MM-dd
  TextColumn get forecastJson => text()();
  DateTimeColumn get fetchedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {stopId, date};
}

/// Device-only offline map areas managed by MapLibre.
class MapAreas extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text()();
  IntColumn get dayIndex => integer()();
  TextColumn get label => text()();
  RealColumn get south => real()();
  RealColumn get west => real()();
  RealColumn get north => real()();
  RealColumn get east => real()();
  IntColumn get regionId => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('not_downloaded'))();
  // not_downloaded | downloading | complete | error | paused
  IntColumn get bytes => integer().withDefault(const Constant(0))();
  IntColumn get estimatedTiles => integer().withDefault(const Constant(0))();
  RealColumn get estimatedMb => real().withDefault(const Constant(0))();
  RealColumn get progress => real().withDefault(const Constant(0))();
  IntColumn get routeVersion => integer().withDefault(const Constant(0))();
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Device-only outbox for offline-first sync to Supabase.
class OutboxItems extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get entityType => text()(); // trip | member | stop | route | weather
  TextColumn get entityId => text()();
  TextColumn get tripId => text()();
  TextColumn get operation => text()(); // upsert | delete
  TextColumn get payloadJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
}

@DriftDatabase(
  tables: [Trips, Members, Stops, Routes, Weathers, MapAreas, OutboxItems],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'trippack_db');
  }
}
