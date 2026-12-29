import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/connectivity_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';
import 'maplibre_offline_service.dart';

class DownloadPackScreen extends ConsumerWidget {
  const DownloadPackScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripAsync = ref.watch(tripStreamProvider(tripId));
    final stops = ref.watch(tripStopsProvider(tripId)).value ?? const [];
    final routes = ref.watch(tripRoutesProvider(tripId)).value ?? const [];
    final areas = ref.watch(tripMapAreasProvider(tripId)).value ?? const [];
    final isOnline = ref.watch(isOnlineProvider).value ?? true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Download pack'),
        actions: [
          IconButton(
            tooltip: 'Rebuild map areas',
            onPressed: () async {
              final trip = tripAsync.value;
              if (trip == null) return;
              await ref.read(tripRepositoryProvider).rebuildMapAreasFromStops(
                    tripId: tripId,
                    planVersion: trip.planVersion,
                  );
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: tripAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => StateMessage(icon: Icons.error_outline, title: 'Error', message: e.toString()),
        data: (trip) {
          if (trip == null) {
            return const StateMessage(icon: Icons.search_off, title: 'Trip not found');
          }

          final totalEstMb =
              areas.fold<double>(0, (sum, a) => sum + a.estimatedMb);
          final completeAreas =
              areas.where((a) => a.status == 'complete').length;
          final allComplete =
              areas.isNotEmpty && completeAreas == areas.length;
          final routeOutdated =
              routes.any((r) => r.planVersion < trip.planVersion);

          final chipKind = !isOnline && !allComplete
              ? PackStatusKind.offline
              : routeOutdated
                  ? PackStatusKind.outdated
                  : allComplete
                      ? PackStatusKind.readyOffline
                      : PackStatusKind.notSaved;

          return ListView(
            padding: const EdgeInsets.all(AppTokens.s16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.s16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusChip(kind: chipKind),
                      const SizedBox(height: AppTokens.s12),
                      Text(
                        'Estimated map storage: ${totalEstMb.toStringAsFixed(1)} MB',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppTokens.s4),
                      Text(
                        'Each area is downloaded only when you tap its button (max ${AppConfig.maxAreaTiles} tiles, ${AppConfig.maxParallelTileRequests} parallel requests).',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s16),
              Text('Checklist', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTokens.s8),
              _ChecklistRow(
                title: 'Trip plan & timeline',
                subtitle: '${stops.length} stops saved on device',
                done: stops.isNotEmpty,
              ),
              const SizedBox(height: AppTokens.s8),
              _ChecklistRow(
                title: 'Routes & directions',
                subtitle: routes.isEmpty
                    ? 'Update route in Planner while online'
                    : '${routes.length} day route(s) saved${routeOutdated ? " · outdated" : ""}',
                done: routes.isNotEmpty && !routeOutdated,
              ),
              const SizedBox(height: AppTokens.s16),
              Text('Map areas', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTokens.s8),
              if (areas.isEmpty)
                StateMessage(
                  icon: Icons.layers_outlined,
                  title: 'No map areas yet',
                  message:
                      'Add stops to your trip, then tap Build areas to prepare offline maps.',
                  actionLabel: 'Build areas',
                  onAction: () => ref
                      .read(tripRepositoryProvider)
                      .rebuildMapAreasFromStops(
                        tripId: tripId,
                        planVersion: trip.planVersion,
                      ),
                )
              else
                ...areas.map(
                  (area) => _MapAreaCard(
                    area: area,
                    tripPlanVersion: trip.planVersion,
                    isOnline: isOnline,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.title,
    required this.subtitle,
    required this.done,
  });

  final String title;
  final String subtitle;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        leading: Icon(
          done ? Icons.check_circle : Icons.radio_button_unchecked,
          color: done ? scheme.primary : context.appColors.textMuted,
        ),
        title: Text(title),
        subtitle: Text(subtitle),
      ),
    );
  }
}

class _MapAreaCard extends ConsumerWidget {
  const _MapAreaCard({
    required this.area,
    required this.tripPlanVersion,
    required this.isOnline,
  });

  final MapArea area;
  final int tripPlanVersion;
  final bool isOnline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDownloading = area.status == 'downloading';
    final isComplete = area.status == 'complete';
    final isOutdated = isComplete && area.routeVersion < tripPlanVersion;
    final repo = ref.read(tripRepositoryProvider);

    return Card(
      margin: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(area.label,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '~${area.estimatedTiles} tiles · ~${area.estimatedMb.toStringAsFixed(1)} MB (z0–14)',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (isComplete && !isOutdated)
                  Icon(Icons.offline_pin,
                      color: Theme.of(context).colorScheme.primary)
                else
                  FilledButton(
                    onPressed: isDownloading
                        ? null
                        : () {
                            if (!isOnline) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content:
                                      Text(AppConfig.offlineDownloadMessage),
                                ),
                              );
                              return;
                            }
                            MapLibreOfflineService.downloadArea(
                              repo: repo,
                              area: area,
                              planVersion: tripPlanVersion,
                            );
                          },
                    child: Text(
                      isOutdated
                          ? 'Update'
                          : area.status == 'error'
                              ? 'Retry'
                              : 'Download',
                    ),
                  ),
              ],
            ),
            if (isDownloading) ...[
              const SizedBox(height: AppTokens.s12),
              LinearProgressIndicator(value: area.progress > 0 ? area.progress : null),
              const SizedBox(height: AppTokens.s4),
              Text(
                '${(area.progress * 100).round()}% downloaded',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (area.errorMessage != null && area.errorMessage!.isNotEmpty) ...[
              const SizedBox(height: AppTokens.s8),
              Text(
                area.errorMessage!,
                style: TextStyle(color: context.appColors.danger, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
