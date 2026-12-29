import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/connectivity_provider.dart';
import '../../core/api/online_services.dart';
import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';

class NearbyScreen extends ConsumerStatefulWidget {
  const NearbyScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends ConsumerState<NearbyScreen> {
  List<SearchResultPlace> _places = const [];
  Map<String, AiSuggestion> _suggestions = const {};
  bool _loading = false;
  bool _goodInRainOnly = false;
  String? _error;

  Future<void> _loadNearby() async {
    final isOnline = ref.read(isOnlineProvider).value ?? true;
    if (!isOnline) {
      setState(() => _error = 'Connect to the internet to find nearby places.');
      return;
    }

    final stops = ref.read(tripStopsProvider(widget.tripId)).value ?? const [];
    final lat = stops.isNotEmpty ? stops.first.lat : 12.4244;
    final lng = stops.isNotEmpty ? stops.first.lng : 75.7382;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final online = ref.read(onlineServicesProvider);
      final places = await online.fetchNearby(lat: lat, lng: lng);
      final ai = await online
          .fetchSuggestions(
            location: stops.isNotEmpty ? stops.first.name : 'Trip area',
            date: DateTime.now().toIso8601String().split('T').first,
            forecastSummary: _goodInRainOnly ? 'Rain likely' : 'Mixed weather',
            candidates: places,
          )
          .catchError((_) => const <AiSuggestion>[]);

      if (mounted) {
        setState(() {
          _places = places;
          _suggestions = {for (final s in ai) s.id: s};
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _goodInRainOnly
        ? _places.where((p) => p.indoor).toList()
        : _places;

    return Scaffold(
      appBar: AppBar(title: const Text('Nearby places')),
      body: Padding(
        padding: const EdgeInsets.all(AppTokens.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppTokens.s8,
              children: [
                FilterChip(
                  label: const Text('Good in rain'),
                  selected: _goodInRainOnly,
                  onSelected: (v) => setState(() => _goodInRainOnly = v),
                ),
                ActionChip(
                  avatar: const Icon(Icons.search, size: 18),
                  label: const Text('Find nearby'),
                  onPressed: _loading ? null : _loadNearby,
                ),
              ],
            ),
            const SizedBox(height: AppTokens.s8),
            Text(
              AppConfig.rainCautionText,
              style: TextStyle(color: context.appColors.warning, fontSize: 13),
            ),
            const SizedBox(height: AppTokens.s12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? StateMessage(
                          icon: Icons.cloud_off,
                          title: 'Could not load nearby places',
                          message: _error,
                          actionLabel: 'Retry',
                          onAction: _loadNearby,
                        )
                      : filtered.isEmpty
                          ? StateMessage(
                              icon: Icons.explore_outlined,
                              title: 'Discover nearby places',
                              message:
                                  'Tap "Find nearby" while online to search OpenStreetMap places near your trip.',
                              actionLabel: 'Find nearby',
                              onAction: _loadNearby,
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppTokens.s8),
                              itemBuilder: (context, i) {
                                final p = filtered[i];
                                final ai = _suggestions[p.id];
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(AppTokens.s12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                p.name,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                            ),
                                            if (p.indoor)
                                              const Chip(
                                                label: Text('Indoor'),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                          ],
                                        ),
                                        Text(
                                          p.category,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                        if (ai != null) ...[
                                          const SizedBox(height: AppTokens.s4),
                                          Text(ai.reason),
                                          Text(
                                            ai.caution,
                                            style: TextStyle(
                                              color: context.appColors.warning,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ] else if (!p.indoor) ...[
                                          const SizedBox(height: AppTokens.s4),
                                          Text(
                                            AppConfig.rainCautionText,
                                            style: TextStyle(
                                              color: context.appColors.warning,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: AppTokens.s8),
                                        Row(
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  openGoogleMapsReviews(
                                                placeName: p.name,
                                                lat: p.lat,
                                                lng: p.lng,
                                              ),
                                              icon: const Icon(
                                                  Icons.open_in_new,
                                                  size: 16),
                                              label: const Text('See reviews'),
                                            ),
                                            const Spacer(),
                                            FilledButton(
                                              onPressed: () async {
                                                await ref
                                                    .read(
                                                        tripRepositoryProvider)
                                                    .addStop(
                                                      tripId: widget.tripId,
                                                      dayIndex: 0,
                                                      name: p.name,
                                                      lat: p.lat,
                                                      lng: p.lng,
                                                      category: p.category,
                                                      osmId: p.osmId,
                                                    );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                          'Added ${p.name} to Day 1'),
                                                    ),
                                                  );
                                                }
                                              },
                                              child: const Text('Add'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
