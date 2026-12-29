import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/theme/liquid_glass.dart';

/// Shows an iOS pill-rounded sheet listing all existing trips so the user can
/// add any browsed place as an intermediate, start, or end stop in that trip.
Future<void> showAddToTripSheet({
  required BuildContext context,
  required String name,
  required double lat,
  required double lng,
  String category = 'place',
  String? osmId,
  int defaultDayIndex = 0,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AddToTripSheet(
      name: name,
      lat: lat,
      lng: lng,
      category: category,
      osmId: osmId,
      defaultDayIndex: defaultDayIndex,
    ),
  );
}

class _AddToTripSheet extends ConsumerStatefulWidget {
  const _AddToTripSheet({
    required this.name,
    required this.lat,
    required this.lng,
    required this.category,
    this.osmId,
    required this.defaultDayIndex,
  });

  final String name;
  final double lat;
  final double lng;
  final String category;
  final String? osmId;
  final int defaultDayIndex;

  @override
  ConsumerState<_AddToTripSheet> createState() => _AddToTripSheetState();
}

class _AddToTripSheetState extends ConsumerState<_AddToTripSheet> {
  String _placement = 'intermediate'; // 'start' | 'intermediate' | 'end'
  late int _dayIndex;

  @override
  void initState() {
    super.initState();
    _dayIndex = widget.defaultDayIndex;
  }

  Future<void> _addToTrip(Trip trip) async {
    HapticFeedback.mediumImpact();
    await ref.read(tripRepositoryProvider).insertStopAtPlacement(
          tripId: trip.id,
          dayIndex: _dayIndex,
          name: widget.name,
          lat: widget.lat,
          lng: widget.lng,
          placement: _placement,
          category: widget.category,
          osmId: widget.osmId,
        );
    if (mounted) {
      Navigator.pop(context);
      final label = _placement == 'start'
          ? 'Start'
          : _placement == 'end'
              ? 'End'
              : 'Intermediate stop';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "${widget.name}" to ${trip.title} ($label)'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final isDark = g.isDark;
    final sheetBg = isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    final cardBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
    final pillBg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);
    final trips = ref.watch(tripsStreamProvider).value ?? const [];

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add to Trip',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: g.text,
                          ),
                        ),
                        Text(
                          widget.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: g.textMuted),
                        ),
                      ],
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    onPressed: () => Navigator.pop(context),
                    child: Text('Close', style: TextStyle(color: g.accent)),
                  ),
                ],
              ),
            ),
            // Placement pills
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Row(
                children: [
                  for (final opt in const [
                    ('start', 'Start'),
                    ('intermediate', 'Intermediate'),
                    ('end', 'End'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          minimumSize: const Size(0, 34),
                          color: _placement == opt.$1 ? g.accent : pillBg,
                          borderRadius: BorderRadius.circular(999),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _placement = opt.$1);
                          },
                          child: Text(
                            opt.$2,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _placement == opt.$1 ? Colors.white : g.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Day pills
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  for (final d in const [(0, 'Day 1'), (1, 'Day 2')])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        minimumSize: const Size(0, 32),
                        color: _dayIndex == d.$1 ? g.accentSoft : pillBg,
                        borderRadius: BorderRadius.circular(999),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _dayIndex = d.$1);
                        },
                        child: Text(
                          d.$2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _dayIndex == d.$1 ? g.accent : g.text,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Flexible(
              child: trips.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No trips yet. Create a trip with a start and end point first.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: g.textMuted),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: trips.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final t = trips[i];
                        return Container(
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: g.accentSoft,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                CupertinoIcons.compass,
                                size: 18,
                                color: g.accent,
                              ),
                            ),
                            title: Text(
                              t.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: g.text,
                              ),
                            ),
                            subtitle: Text(
                              '${t.startDate} to ${t.endDate}',
                              style: TextStyle(fontSize: 12, color: g.textMuted),
                            ),
                            trailing: CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              minimumSize: const Size(0, 32),
                              color: g.accent,
                              borderRadius: BorderRadius.circular(999),
                              onPressed: () => _addToTrip(t),
                              child: const Text(
                                'Add',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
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
