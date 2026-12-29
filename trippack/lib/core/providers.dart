import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api/online_services.dart';
import 'db/app_database.dart';
import 'db/trip_repository.dart';
import 'sync/sync_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final tripRepositoryProvider = Provider<TripRepository>((ref) {
  return TripRepository(ref.watch(appDatabaseProvider));
});

final onlineServicesProvider = Provider<OnlineServices>((ref) {
  return OnlineServices();
});

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(ref.watch(appDatabaseProvider));
});

final tripsStreamProvider = StreamProvider<List<Trip>>((ref) {
  return ref.watch(tripRepositoryProvider).watchTrips();
});

final tripStreamProvider = StreamProvider.family<Trip?, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchTrip(tripId);
});

final tripStopsProvider = StreamProvider.family<List<Stop>, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchTripStops(tripId);
});

final tripRoutesProvider = StreamProvider.family<List<Route>, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchTripRoutes(tripId);
});

final tripMembersProvider = StreamProvider.family<List<Member>, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchMembers(tripId);
});

final tripMapAreasProvider = StreamProvider.family<List<MapArea>, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchMapAreas(tripId);
});

final pendingOutboxCountProvider = StreamProvider<int>((ref) {
  return ref.watch(tripRepositoryProvider).watchPendingOutboxCount();
});
