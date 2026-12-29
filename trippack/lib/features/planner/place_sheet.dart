import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/online_services.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';

Future<void> showPlaceSheet({
  required BuildContext context,
  required Stop stop,
  required int dayCount,
  required String dayDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PlaceSheet(
      stop: stop,
      dayCount: dayCount,
      dayDate: dayDate,
    ),
  );
}

class _PlaceSheet extends ConsumerStatefulWidget {
  const _PlaceSheet({
    required this.stop,
    required this.dayCount,
    required this.dayDate,
  });

  final Stop stop;
  final int dayCount;
  final String dayDate;

  @override
  ConsumerState<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends ConsumerState<_PlaceSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _noteCtrl;
  late int _visitMinutes;
  late int _dayIndex;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.stop.name);
    _noteCtrl = TextEditingController(text: widget.stop.note);
    _visitMinutes = widget.stop.visitMinutes;
    _dayIndex = widget.stop.dayIndex;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(tripRepositoryProvider).updateStop(
          stopId: widget.stop.id,
          name: _nameCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
          visitMinutes: _visitMinutes,
          dayIndex: _dayIndex,
        );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    await ref.read(tripRepositoryProvider).deleteStop(widget.stop.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isWaterOrTrail = widget.stop.category.contains('water') ||
        widget.stop.category.contains('trail') ||
        widget.stop.name.toLowerCase().contains('falls');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppTokens.s16,
        0,
        AppTokens.s16,
        MediaQuery.of(context).viewInsets.bottom + AppTokens.s24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.stop.category,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppTokens.s8),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Stop name'),
            ),
            const SizedBox(height: AppTokens.s12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _dayIndex,
                    decoration: const InputDecoration(labelText: 'Day'),
                    items: List.generate(
                      widget.dayCount,
                      (i) => DropdownMenuItem(value: i, child: Text('Day ${i + 1}')),
                    ),
                    onChanged: (v) {
                      if (v != null) setState(() => _dayIndex = v);
                    },
                  ),
                ),
                const SizedBox(width: AppTokens.s12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _visitMinutes,
                    decoration: const InputDecoration(labelText: 'Visit time'),
                    items: const [15, 30, 45, 60, 90, 120, 180]
                        .map((m) => DropdownMenuItem(value: m, child: Text('$m min')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _visitMinutes = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Note',
                hintText: 'Parking, entry fee, timing tips...',
              ),
            ),
            if (isWaterOrTrail) ...[
              const SizedBox(height: AppTokens.s12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppTokens.s12),
                decoration: BoxDecoration(
                  color: context.appColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppTokens.radius),
                ),
                child: Text(
                  AppConfig.rainCautionText,
                  style: TextStyle(color: context.appColors.warning),
                ),
              ),
            ],
            const SizedBox(height: AppTokens.s12),
            OutlinedButton.icon(
              onPressed: () => openGoogleMapsReviews(
                placeName: widget.stop.name,
                lat: widget.stop.lat,
                lng: widget.stop.lng,
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('See reviews in Google Maps'),
            ),
            const SizedBox(height: AppTokens.s16),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _remove,
                  icon: Icon(Icons.delete_outline, color: context.appColors.danger),
                  label: Text(
                    'Remove',
                    style: TextStyle(color: context.appColors.danger),
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
