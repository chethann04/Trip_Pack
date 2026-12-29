import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum PackStatusKind {
  notSaved,
  downloading,
  readyOffline,
  outdated,
  offline,
}

/// Status chip following DESIGN.md: never use colour alone; always include icon + text.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.kind,
    this.downloadingDone,
    this.downloadingTotal,
  });

  final PackStatusKind kind;
  final int? downloadingDone;
  final int? downloadingTotal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    final (IconData icon, String label, Color fg, Color bg) = switch (kind) {
      PackStatusKind.notSaved => (
          Icons.cloud_download_outlined,
          'Not saved for offline',
          colors.textMuted,
          colors.textMuted.withValues(alpha: 0.12),
        ),
      PackStatusKind.downloading => (
          Icons.downloading_rounded,
          (downloadingDone != null && downloadingTotal != null)
              ? 'Downloading $downloadingDone of $downloadingTotal'
              : 'Downloading...',
          scheme.primary,
          scheme.primary.withValues(alpha: 0.12),
        ),
      PackStatusKind.readyOffline => (
          Icons.offline_pin_outlined,
          'Ready offline ✓',
          scheme.primary,
          scheme.primary.withValues(alpha: 0.14),
        ),
      PackStatusKind.outdated => (
          Icons.update_rounded,
          'Route outdated · Update when online',
          colors.warning,
          colors.warning.withValues(alpha: 0.14),
        ),
      PackStatusKind.offline => (
          Icons.cloud_off_outlined,
          'Offline',
          colors.textMuted,
          colors.textMuted.withValues(alpha: 0.12),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTokens.radius),
        border: Border.all(color: fg.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable empty / error / offline message block with optional retry action.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: colors.textMuted),
            const SizedBox(height: AppTokens.s12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: AppTokens.s8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppTokens.s16),
              OutlinedButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
