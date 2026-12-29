import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/connectivity_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';

class TripsHomeScreen extends ConsumerWidget {
  const TripsHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripsAsync = ref.watch(tripsStreamProvider);
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    final pendingSync = ref.watch(pendingOutboxCountProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TripPack'),
        actions: [
          if (!isOnline)
            const Padding(
              padding: EdgeInsets.only(right: AppTokens.s8),
              child: StatusChip(kind: PackStatusKind.offline),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'spike') context.push('/spike');
              if (value == 'about') context.push('/about');
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'spike',
                child: Text('Offline map check (Phase 0)'),
              ),
              PopupMenuItem(
                value: 'about',
                child: Text('Attribution & privacy'),
              ),
            ],
          ),
        ],
      ),
      body: tripsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => StateMessage(
          icon: Icons.error_outline,
          title: 'Could not load trips',
          message: err.toString(),
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(tripsStreamProvider),
        ),
        data: (trips) {
          return Column(
            children: [
              if (pendingSync > 0 && isOnline)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(
                    AppTokens.s16,
                    AppTokens.s4,
                    AppTokens.s16,
                    AppTokens.s8,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s12,
                    vertical: AppTokens.s8,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppTokens.radius),
                  ),
                  child: Text(
                    '$pendingSync local change(s) waiting to sync',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              Expanded(
                child: trips.isEmpty
                    ? StateMessage(
                        icon: Icons.terrain_outlined,
                        title: 'No trips yet',
                        message:
                            'Plan a trip, download the map pack, and travel with no network.',
                        actionLabel: 'New trip',
                        onAction: () => context.push('/trips/new'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppTokens.s16),
                        itemCount: trips.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppTokens.s12),
                        itemBuilder: (context, i) => _TripCard(trip: trips[i]),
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
                        child: FilledButton.icon(
                          onPressed: () => context.push('/trips/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('New trip'),
                        ),
                      ),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _showJoinDialog(context, ref, isOnline),
                          icon: const Icon(Icons.group_add_outlined),
                          label: const Text('Join with code'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showJoinDialog(
    BuildContext context,
    WidgetRef ref,
    bool isOnline,
  ) async {
    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connect to the internet to join a shared trip.'),
        ),
      );
      return;
    }

    final codeController = TextEditingController();
    final nameController = TextEditingController(text: 'Friend');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join with code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Invite code (8+ characters)',
                hintText: 'e.g. K7M9P2QR',
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Your display name',
              ),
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
            child: const Text('Join'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final code = codeController.text.trim();
    if (code.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invite code must be at least 8 characters.')),
      );
      return;
    }

    try {
      final trip = await ref.read(syncServiceProvider).joinTripByCode(
            code: code,
            displayName: nameController.text.trim(),
          );
      if (trip != null && context.mounted) {
        context.push('/trips/${trip.id}');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }
}

class _TripCard extends ConsumerWidget {
  const _TripCard({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final areas = ref.watch(tripMapAreasProvider(trip.id)).value ?? const [];
    final routes = ref.watch(tripRoutesProvider(trip.id)).value ?? const [];

    PackStatusKind status = PackStatusKind.notSaved;
    int? done;
    int? total;

    if (areas.isNotEmpty) {
      final downloading = areas.where((a) => a.status == 'downloading').length;
      final complete = areas.where((a) => a.status == 'complete').length;
      final outdated = routes.any((r) => r.planVersion < trip.planVersion) ||
          areas.any((a) => a.status == 'complete' && a.routeVersion < trip.planVersion);

      if (downloading > 0) {
        status = PackStatusKind.downloading;
        done = complete;
        total = areas.length;
      } else if (complete == areas.length && !outdated) {
        status = PackStatusKind.readyOffline;
      } else if (outdated) {
        status = PackStatusKind.outdated;
      }
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radius),
        onTap: () => context.push('/trips/${trip.id}'),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trip.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'delete') {
                        await ref.read(tripRepositoryProvider).deleteTrip(trip.id);
                      } else if (value == 'pack') {
                        context.push('/trips/${trip.id}/pack');
                      } else if (value == 'travel') {
                        context.push('/trips/${trip.id}/travel');
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'pack', child: Text('Download pack')),
                      PopupMenuItem(value: 'travel', child: Text('Trip mode')),
                      PopupMenuItem(value: 'delete', child: Text('Delete trip')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.s4),
              Text(
                '${trip.startDate} to ${trip.endDate}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppTokens.s12),
              StatusChip(
                kind: status,
                downloadingDone: done,
                downloadingTotal: total,
              ),
              if (!AppConfig.hasApiConfig) ...[
                const SizedBox(height: AppTokens.s8),
                Text(
                  'Offline-first mode · synced via Neon API when online',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
