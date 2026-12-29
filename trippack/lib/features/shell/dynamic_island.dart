import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/active_trip_provider.dart';

/// iOS Dynamic Island-style live trip capsule shown at the top center
/// while a trip is actively running. Tap to expand for details & Stop button.
///
/// Note: true OS-level Live Activity / Dynamic Island outside the app window
/// requires native iOS ActivityKit or an Android foreground notification.
class DynamicIslandBar extends ConsumerStatefulWidget {
  const DynamicIslandBar({super.key, this.onStop});

  final VoidCallback? onStop;

  @override
  ConsumerState<DynamicIslandBar> createState() => _DynamicIslandBarState();
}

class _DynamicIslandBarState extends ConsumerState<DynamicIslandBar> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeTripProvider);
    if (active == null) return const SizedBox.shrink();

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _expanded = !_expanded);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              width: _expanded ? 330 : 210,
              padding: EdgeInsets.symmetric(
                horizontal: _expanded ? 16 : 12,
                vertical: _expanded ? 14 : 8,
              ),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(_expanded ? 28 : 999),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: _expanded
                  ? _ExpandedContent(
                      active: active,
                      onStop: () {
                        HapticFeedback.mediumImpact();
                        setState(() => _expanded = false);
                        ref.read(activeTripProvider.notifier).stopTrip();
                        widget.onStop?.call();
                      },
                    )
                  : _CompactContent(active: active),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactContent extends StatelessWidget {
  const _CompactContent({required this.active});

  final ActiveTripState active;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: Color(0xFF34C759),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            active.nextStopName,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          active.formattedElapsed,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF34C759),
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ExpandedContent extends StatelessWidget {
  const _ExpandedContent({
    required this.active,
    required this.onStop,
  });

  final ActiveTripState active;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: const Color(0xFF34C759).withValues(alpha: 0.22),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                CupertinoIcons.location_fill,
                size: 16,
                color: Color(0xFF34C759),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active.tripTitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Next: ${active.nextStopName}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              active.formattedElapsed,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF34C759),
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Stops ${active.stopsDone}/${active.stopsTotal}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(vertical: 7),
                minimumSize: const Size(0, 32),
                color: const Color(0xFFFF3B30),
                borderRadius: BorderRadius.circular(999),
                onPressed: onStop,
                child: const Text(
                  'Stop Trip',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
