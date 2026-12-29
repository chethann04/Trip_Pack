import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/db/app_database.dart';
import '../../core/db/demo_seed.dart';
import '../../core/theme/liquid_glass.dart';

class PackPhaseCheck {
  PackPhaseCheck(this.id, this.label, this.done);
  final String id;
  final String label;
  bool done;
}

class GearCheckItem {
  GearCheckItem(this.id, this.label, this.checked);
  final String id;
  final String label;
  bool checked;
}

class GroupMemberInfo {
  const GroupMemberInfo(this.initials, this.role, this.status, this.synced, this.device);
  final String initials;
  final String role;
  final String status;
  final bool synced;
  final String device;
}

Color _iosBg(bool isDark) =>
    isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);

Color _iosCard(bool isDark) =>
    isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);

Color _iosSeparator(bool isDark) =>
    isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);

/// Full iOS-style Timeline page with segmented day filter and grouped inset cards.
class TimelineTabPage extends StatefulWidget {
  const TimelineTabPage({
    super.key,
    required this.trip,
    required this.stops,
    required this.forestOffline,
    required this.onToggleVisited,
    required this.onJumpToStop,
    required this.onAddStop,
  });

  final Trip trip;
  final List<Stop> stops;
  final bool forestOffline;
  final ValueChanged<Stop> onToggleVisited;
  final ValueChanged<Stop> onJumpToStop;
  final VoidCallback onAddStop;

  @override
  State<TimelineTabPage> createState() => _TimelineTabPageState();
}

class _TimelineTabPageState extends State<TimelineTabPage> {
  int _filterDay = -1; // -1 = All

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final isDark = g.isDark;
    final visible = _filterDay == -1
        ? widget.stops
        : widget.stops.where((s) => s.dayIndex == _filterDay).toList();
    final visitedCount = widget.stops.where((s) => s.visitedAt != null).length;
    final progress =
        widget.stops.isEmpty ? 0.0 : visitedCount / widget.stops.length;

    return ColoredBox(
      color: _iosBg(isDark),
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Timeline',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              color: g.text,
                            ),
                          ),
                        ),
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          color: g.accentSoft,
                          borderRadius: BorderRadius.circular(99),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            widget.onAddStop();
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CupertinoIcons.add, size: 15, color: g.accent),
                              const SizedBox(width: 4),
                              Text(
                                'Add',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: g.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.trip.title} · $visitedCount of ${widget.stops.length} visited',
                      style: TextStyle(fontSize: 14, color: g.textMuted),
                    ),
                    const SizedBox(height: 14),
                    // iOS progress card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _iosCard(isDark),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(
                                widget.forestOffline
                                    ? CupertinoIcons.airplane
                                    : CupertinoIcons.cloud_upload,
                                size: 16,
                                color: widget.forestOffline ? g.amber : g.accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  widget.forestOffline
                                      ? 'Offline Read/Write (Drift SQLite)'
                                      : 'Synced locally · Ready for Forest',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: g.text,
                                  ),
                                ),
                              ),
                              Text(
                                '${(progress * 100).round()}%',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: g.accent,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 6,
                              backgroundColor: _iosSeparator(isDark),
                              valueColor: AlwaysStoppedAnimation(g.accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Native iOS Pill Segmented Control
                    _IosPillToggle<int>(
                      value: _filterDay,
                      options: const [(-1, 'All'), (0, 'Day 1'), (1, 'Day 2')],
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        setState(() => _filterDay = v);
                      },
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              sliver: SliverToBoxAdapter(
                child: Container(
                  decoration: BoxDecoration(
                    color: _iosCard(isDark),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < visible.length; i++) ...[
                        _TimelineIosRow(
                          index: i,
                          stop: visible[i],
                          onToggleVisited: () {
                            HapticFeedback.selectionClick();
                            widget.onToggleVisited(visible[i]);
                          },
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.onJumpToStop(visible[i]);
                          },
                        ),
                        if (i < visible.length - 1)
                          Divider(
                            height: 1,
                            indent: 58,
                            color: _iosSeparator(isDark),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineIosRow extends StatelessWidget {
  const _TimelineIosRow({
    required this.index,
    required this.stop,
    required this.onToggleVisited,
    required this.onTap,
  });

  final int index;
  final Stop stop;
  final VoidCallback onToggleVisited;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final meta = parseStopMeta(stop);
    final isVisited = stop.visitedAt != null;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: onToggleVisited,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isVisited ? g.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isVisited ? g.accent : g.textMuted.withValues(alpha: 0.4),
                    width: 2,
                  ),
                ),
                child: isVisited
                    ? const Icon(CupertinoIcons.checkmark, size: 15, color: Colors.white)
                    : Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: g.text,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          stop.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: g.text,
                            decoration: isVisited ? TextDecoration.none : null,
                          ),
                        ),
                      ),
                      Text(
                        'D${stop.dayIndex + 1} · ${meta.time}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: g.textMuted,
                        ),
                      ),
                    ],
                  ),
                  if (stop.note.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      stop.note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: g.textMuted),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        meta.elevation,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: g.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SignalBadge(signal: meta.signal),
                      const Spacer(),
                      Icon(
                        CupertinoIcons.chevron_right,
                        size: 14,
                        color: g.textMuted.withValues(alpha: 0.6),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full iOS-style Offline Pack page.
class PackTabPage extends StatelessWidget {
  const PackTabPage({
    super.key,
    required this.trip,
    required this.isDownloaded,
    required this.isDownloading,
    required this.downloadProgress,
    required this.downloadStage,
    required this.phase0Checks,
    required this.onDownload,
    required this.onPurge,
    required this.onTogglePhaseCheck,
  });

  final Trip trip;
  final bool isDownloaded;
  final bool isDownloading;
  final int downloadProgress;
  final String downloadStage;
  final List<PackPhaseCheck> phase0Checks;
  final VoidCallback onDownload;
  final VoidCallback onPurge;
  final ValueChanged<PackPhaseCheck> onTogglePhaseCheck;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final isDark = g.isDark;

    return ColoredBox(
      color: _iosBg(isDark),
      child: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
          children: [
            Text(
              'Offline Pack',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                color: g.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Plan online, download once, travel with zero signal.',
              style: TextStyle(fontSize: 14, color: g.textMuted),
            ),
            const SizedBox(height: 16),
            // Hero Pack Card
            Container(
              height: 132,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: g.accent,
                boxShadow: [
                  BoxShadow(
                    color: g.accent.withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          isDownloaded
                              ? 'READY OFFLINE'
                              : isDownloading
                                  ? 'DOWNLOADING $downloadProgress%'
                                  : 'NOT SAVED',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        '40.2 MB',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${trip.title} · Pack v3',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Hassan → Mullayanagiri → Kemmangundi · z0–z14',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Progress & storage card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _iosCard(isDark),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          downloadStage,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: g.text,
                          ),
                        ),
                      ),
                      Text(
                        '$downloadProgress%',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDownloaded ? g.accent : g.amber,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: downloadProgress / 100.0,
                      minHeight: 7,
                      backgroundColor: _iosSeparator(isDark),
                      valueColor: AlwaysStoppedAnimation(
                        isDownloaded ? g.accent : (isDownloading ? g.amber : g.rose),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _StorageChip(label: 'Topo Tiles', value: '38.4 MB', isDark: isDark),
                      const SizedBox(width: 8),
                      _StorageChip(label: 'Route', value: '1.2 MB', isDark: isDark),
                      const SizedBox(width: 8),
                      _StorageChip(label: 'DB', value: '0.4 MB', isDark: isDark),
                      const SizedBox(width: 8),
                      _StorageChip(label: 'Pins', value: '0.2 MB', isDark: isDark),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: CupertinoButton(
                          color: g.accent,
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          onPressed: isDownloading ? null : onDownload,
                          child: Text(
                            isDownloading
                                ? 'Downloading...'
                                : isDownloaded
                                    ? 'Re-verify Pack'
                                    : 'Download Pack',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      CupertinoButton(
                        color: g.roseSoft,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                        onPressed: (!isDownloaded || isDownloading) ? null : onPurge,
                        child: Text(
                          'Purge',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: g.rose,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(
                'PHASE 0 OFFLINE PROOF',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: g.textMuted,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: _iosCard(isDark),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < phase0Checks.length; i++) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTogglePhaseCheck(phase0Checks[i]);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                phase0Checks[i].label,
                                style: TextStyle(fontSize: 14, color: g.text),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: (phase0Checks[i].done && isDownloaded)
                                    ? g.accentSoft
                                    : g.roseSoft,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                (phase0Checks[i].done && isDownloaded) ? 'PASS' : 'PENDING',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: (phase0Checks[i].done && isDownloaded)
                                      ? g.accent
                                      : g.rose,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (i < phase0Checks.length - 1)
                      Divider(height: 1, indent: 16, color: _iosSeparator(isDark)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StorageChip extends StatelessWidget {
  const _StorageChip({
    required this.label,
    required this.value,
    required this.isDark,
  });

  final String label;
  final String value;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: _iosBg(isDark),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: g.text),
            ),
            Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9, color: g.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth pill-shaped iOS segmented toggle (no boxy square corners).
class _IosPillToggle<T> extends StatelessWidget {
  const _IosPillToggle({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final isDark = g.isDark;
    final activeIdx = options.indexWhere((o) => o.$1 == value).clamp(0, options.length - 1);

    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE5E5EA),
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth / options.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: activeIdx * w,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF3A3A3C) : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final opt in options)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onChanged(opt.$1),
                        child: Center(
                          child: Text(
                            opt.$2,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: opt.$1 == value ? FontWeight.w600 : FontWeight.w500,
                              color: g.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Full iOS-style Group & Sync page.
class GroupTabPage extends StatelessWidget {
  const GroupTabPage({
    super.key,
    required this.trip,
    required this.members,
    required this.gear,
    required this.syncQueue,
    required this.onToggleGear,
  });

  final Trip trip;
  final List<GroupMemberInfo> members;
  final List<GearCheckItem> gear;
  final List<String> syncQueue;
  final ValueChanged<GearCheckItem> onToggleGear;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final isDark = g.isDark;

    return ColoredBox(
      color: _iosBg(isDark),
      child: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Group',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: g.text,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: syncQueue.isNotEmpty ? g.amberSoft : g.accentSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${syncQueue.length} Pending',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: syncQueue.isNotEmpty ? g.amber : g.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '3/4 Android devices verified with Pack v3',
              style: TextStyle(fontSize: 14, color: g.textMuted),
            ),
            const SizedBox(height: 16),
            // Invite code / Neon sync shortcut
            Container(
              decoration: BoxDecoration(
                color: _iosCard(isDark),
                borderRadius: BorderRadius.circular(20),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: g.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(CupertinoIcons.person_add, color: g.accent, size: 18),
                ),
                title: Text(
                  'Invite Code: ${trip.inviteCode}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: g.text),
                ),
                subtitle: Text(
                  'Share & sync with Neon API',
                  style: TextStyle(fontSize: 12, color: g.textMuted),
                ),
                trailing: Icon(CupertinoIcons.chevron_right, size: 16, color: g.textMuted),
                onTap: () => context.push('/trips/${trip.id}/share'),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(
                'MEMBERS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: g.textMuted,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: _iosCard(isDark),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < members.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: g.accentSoft,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              members[i].initials,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: g.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  members[i].role,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: g.text,
                                  ),
                                ),
                                Text(
                                  members[i].device,
                                  style: TextStyle(fontSize: 12, color: g.textMuted),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: members[i].synced ? g.accentSoft : g.amberSoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              members[i].status,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: members[i].synced ? g.accent : g.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (i < members.length - 1)
                      Divider(height: 1, indent: 64, color: _iosSeparator(isDark)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(
                'SHARED OFFLINE GEAR CHECKLIST',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: g.textMuted,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: _iosCard(isDark),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < gear.length; i++) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onToggleGear(gear[i]);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: gear[i].checked ? g.accent : Colors.transparent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: gear[i].checked
                                      ? g.accent
                                      : g.textMuted.withValues(alpha: 0.45),
                                  width: 2,
                                ),
                              ),
                              child: gear[i].checked
                                  ? const Icon(CupertinoIcons.checkmark, size: 12, color: Colors.white)
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                gear[i].label,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: gear[i].checked ? g.textMuted : g.text,
                                  decoration: gear[i].checked ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (i < gear.length - 1)
                      Divider(height: 1, indent: 50, color: _iosSeparator(isDark)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(
                'OFFLINE MUTATION QUEUE',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: g.textMuted,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _iosCard(isDark),
                borderRadius: BorderRadius.circular(20),
              ),
              child: syncQueue.isEmpty
                  ? Text(
                      'All local changes synced. Switch to Forest · Off on the Map tab and edit gear or add a waypoint to test offline queueing.',
                      style: TextStyle(fontSize: 13, color: g.textMuted),
                    )
                  : Column(
                      children: [
                        for (final item in syncQueue)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Icon(CupertinoIcons.clock_fill, size: 15, color: g.amber),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: g.text,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Queued',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: g.amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
