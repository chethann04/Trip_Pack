import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/connectivity_provider.dart';
import '../../core/api/online_services.dart';
import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';
import '../trips/add_to_trip_sheet.dart';

class AddPlaceScreen extends ConsumerStatefulWidget {
  const AddPlaceScreen({
    super.key,
    required this.tripId,
    required this.dayIndex,
  });

  final String tripId;
  final int dayIndex;

  @override
  ConsumerState<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends ConsumerState<AddPlaceScreen> {
  final _searchController = TextEditingController();
  List<SearchResultPlace> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final isOnline = ref.read(isOnlineProvider).value ?? true;
    if (!isOnline) {
      setState(() => _error = AppConfig.offlineSearchMessage);
      return;
    }
    final q = _searchController.text.trim();
    if (q.length < 2) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results =
          await ref.read(onlineServicesProvider).searchPlaces(query: q);
      setState(() => _results = results);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addPlace(SearchResultPlace p) async {
    await showAddToTripSheet(
      context: context,
      name: p.name,
      lat: p.lat,
      lng: p.lng,
      category: p.category,
      osmId: p.osmId,
      defaultDayIndex: widget.dayIndex,
    );
  }

  Future<void> _addManualCoordinate() async {
    final nameCtrl = TextEditingController();
    final latCtrl = TextEditingController(text: '12.4244');
    final lngCtrl = TextEditingController(text: '75.7382');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add custom stop'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: AppTokens.s8),
            TextField(
              controller: latCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Latitude'),
            ),
            const SizedBox(height: AppTokens.s8),
            TextField(
              controller: lngCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(labelText: 'Longitude'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok == true) {
      final lat = double.tryParse(latCtrl.text.trim());
      final lng = double.tryParse(lngCtrl.text.trim());
      if (lat == null || lng == null) return;
      await ref.read(tripRepositoryProvider).addStop(
            tripId: widget.tripId,
            dayIndex: widget.dayIndex,
            name: nameCtrl.text.trim().isEmpty ? 'Custom stop' : nameCtrl.text.trim(),
            lat: lat,
            lng: lng,
          );
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = ref.watch(isOnlineProvider).value ?? true;
    return Scaffold(
      appBar: AppBar(title: Text('Add place · Day ${widget.dayIndex + 1}')),
      body: Padding(
        padding: const EdgeInsets.all(AppTokens.s16),
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Search a place (press Enter)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: _search,
                  icon: const Icon(Icons.arrow_forward),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _addManualCoordinate,
                    icon: const Icon(Icons.pin_drop_outlined),
                    label: const Text('Add coordinates'),
                  ),
                ),
                const SizedBox(width: AppTokens.s12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Pick on map'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.s16),
            if (!isOnline)
              const Padding(
                padding: EdgeInsets.only(bottom: AppTokens.s12),
                child: StatusChip(kind: PackStatusKind.offline),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? StateMessage(
                          icon: isOnline ? Icons.error_outline : Icons.cloud_off,
                          title: isOnline ? 'Search unavailable' : 'Offline',
                          message: _error,
                          actionLabel: isOnline ? 'Retry' : null,
                          onAction: isOnline ? _search : null,
                        )
                      : _results.isEmpty
                          ? StateMessage(
                              icon: Icons.place_outlined,
                              title: 'Search for stops',
                              message: isOnline
                                  ? 'Type a place name and press Search, or long-press the planner map.'
                                  : AppConfig.offlineSearchMessage,
                            )
                          : ListView.separated(
                              itemCount: _results.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppTokens.s8),
                              itemBuilder: (context, i) {
                                final r = _results[i];
                                return Card(
                                  child: ListTile(
                                    leading: const Icon(Icons.place_outlined),
                                    title: Text(r.name),
                                    subtitle: Text(
                                      r.label.isNotEmpty ? r.label : r.category,
                                    ),
                                    trailing: FilledButton(
                                      style: FilledButton.styleFrom(
                                        shape: const StadiumBorder(),
                                      ),
                                      onPressed: () => _addPlace(r),
                                      child: const Text('Add to Trip'),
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
