import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';
import '../../core/utils/timeline_calculator.dart';

class ReviewPlanScreen extends ConsumerWidget {
  const ReviewPlanScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripAsync = ref.watch(tripStreamProvider(tripId));
    final stops = ref.watch(tripStopsProvider(tripId)).value ?? const [];
    final routes = ref.watch(tripRoutesProvider(tripId)).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Review plan')),
      body: tripAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => StateMessage(icon: Icons.error_outline, title: 'Error', message: e.toString()),
        data: (trip) {
          if (trip == null) {
            return const StateMessage(icon: Icons.search_off, title: 'Trip not found');
          }

          final totalDist = routes.fold<double>(0, (sum, r) => sum + r.distanceM);
          final totalDur = routes.fold<double>(0, (sum, r) => sum + r.durationS);
          final days = stops.map((s) => s.dayIndex).toSet().toList()..sort();

          return ListView(
            padding: const EdgeInsets.all(AppTokens.s16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.s16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trip.title, style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: AppTokens.s4),
                      Text('${trip.startDate} to ${trip.endDate}',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: AppTokens.s12),
                      Row(
                        children: [
                          _MetricTile(label: 'Distance', value: formatDistanceKm(totalDist)),
                          const SizedBox(width: AppTokens.s16),
                          _MetricTile(label: 'Drive time', value: formatDuration(totalDur)),
                          const SizedBox(width: AppTokens.s16),
                          _MetricTile(label: 'Stops', value: '${stops.length}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.s16),
                  child: Row(
                    children: [
                      Icon(Icons.water_drop_outlined, color: context.appColors.warning),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: Text(
                          AppConfig.rainCautionText,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.s16),
              for (final d in days) ...[
                Text('Day ${d + 1}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppTokens.s8),
                ...stops
                    .where((s) => s.dayIndex == d)
                    .map((s) => Card(
                          margin: const EdgeInsets.only(bottom: AppTokens.s8),
                          child: ListTile(
                            title: Text(s.name),
                            subtitle: Text('${s.visitMinutes} min · ${s.category}'),
                          ),
                        )),
                const SizedBox(height: AppTokens.s12),
              ],
              const SizedBox(height: AppTokens.s16),
              FilledButton.icon(
                onPressed: () async {
                  final repo = ref.read(tripRepositoryProvider);
                  await repo.updateTrip(tripId: tripId, finalised: true);
                  await repo.rebuildMapAreasFromStops(
                    tripId: tripId,
                    planVersion: trip.planVersion,
                  );
                  if (context.mounted) {
                    context.push('/trips/$tripId/pack');
                  }
                },
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Finalise & prepare download pack'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
