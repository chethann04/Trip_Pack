import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../core/config/app_config.dart';
import '../../core/db/app_database.dart';
import '../../core/db/demo_seed.dart';
import '../../core/providers.dart';
import '../../core/providers/active_trip_provider.dart';
import '../../core/theme/liquid_glass.dart';
import '../../core/utils/tile_estimator.dart';
import '../pack/maplibre_offline_service.dart';
import '../trips/add_to_trip_sheet.dart';
import 'dynamic_island.dart';
import 'ios_tab_pages.dart';

enum _ShellTab { map, timeline, pack, group }
enum _PackStatus { downloaded, downloading, notDownloaded }

class LiquidGlassShell extends ConsumerStatefulWidget {
  const LiquidGlassShell({super.key});

  @override
  ConsumerState<LiquidGlassShell> createState() => _LiquidGlassShellState();
}

class _LiquidGlassShellState extends ConsumerState<LiquidGlassShell> {
  _ShellTab _activeTab = _ShellTab.map;
  _PackStatus _packStatus = _PackStatus.downloaded;
  int _downloadProgress = 100;
  String _downloadStage = 'SHA-256 Verified · Ready for Forest';
  bool _forestOffline = false;
  bool _satelliteLayer = false;
  String? _activeTripId;
  String? _selectedStopId;
  bool _seeding = true;

  MapLibreMapController? _mapController;
  Circle? _gpsCircle;
  bool _gpsRunning = false;
  double _gpsProgress = 0;
  Timer? _gpsTimer;
  Timer? _downloadTimer;

  String? _toastText;
  Color _toastDotColor = const Color(0xFF10B981);
  Timer? _toastTimer;

  final List<String> _syncQueue = [];

  final List<GroupMemberInfo> _members = const [
    GroupMemberInfo('LN', 'Lead Navigator', 'Pack v3 Ready', true, 'Android · Offline Map Verified'),
    GroupMemberInfo('DR', 'Driver', 'Pack v3 Ready', true, 'Android · GPS High-Accuracy'),
    GroupMemberInfo('FG', 'First Aid & Gear', 'Pack v3 Ready', true, 'Android · Checklists Cached'),
    GroupMemberInfo('TL', 'Trail Log', 'Pending v3 Sync', false, 'Needs 40.2 MB download'),
  ];

  final List<GearCheckItem> _gear = [
    GearCheckItem('g1', 'Offline TripPack verified in Airplane Mode', true),
    GearCheckItem('g2', '20,000 mAh power bank + USB-C cables', true),
    GearCheckItem('g3', 'Rain shells & headlamp for ridge mist', false),
    GearCheckItem('g4', 'First-aid kit & 4L drinking water', false),
  ];

  final List<PackPhaseCheck> _phase0Checks = [
    PackPhaseCheck('p1', 'Offline corridor tiles cached (z0–z14)', true),
    PackPhaseCheck('p2', 'Route polyline renders with zero network', true),
    PackPhaseCheck('p3', 'Timeline & notes persist in local store', true),
    PackPhaseCheck('p4', 'Offline mutations queue & sync cleanly', true),
  ];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _gpsTimer?.cancel();
    _downloadTimer?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await MapLibreOfflineService.ensureConfigured();
    final trip = await ensureInitialChikmagalurTrip(ref.read(tripRepositoryProvider));
    if (!mounted) return;
    setState(() {
      _activeTripId = trip.id;
      _seeding = false;
    });
  }

  void _showToast(String text, {String tone = 'ok'}) {
    _toastTimer?.cancel();
    setState(() {
      _toastText = text;
      _toastDotColor = tone == 'warn'
          ? const Color(0xFFF59E0B)
          : tone == 'danger'
              ? const Color(0xFFF43F5E)
              : const Color(0xFF10B981);
    });
    _toastTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _toastText = null);
    });
  }

  double _totalDistanceKm(List<Stop> stops) {
    var total = 0.0;
    for (var i = 0; i < stops.length - 1; i++) {
      total += haversineKm(
        GeoPoint(stops[i].lat, stops[i].lng),
        GeoPoint(stops[i + 1].lat, stops[i + 1].lng),
      );
    }
    return total;
  }

  ({double lat, double lng, Stop nextStop, double kmDone, double kmTotal})
      _interpolatedGps(List<Stop> stops) {
    if (stops.length < 2) {
      final s = stops.first;
      return (lat: s.lat, lng: s.lng, nextStop: s, kmDone: 0, kmTotal: 0);
    }
    final segs = <double>[];
    var total = 0.0;
    for (var i = 0; i < stops.length - 1; i++) {
      final d = haversineKm(
        GeoPoint(stops[i].lat, stops[i].lng),
        GeoPoint(stops[i + 1].lat, stops[i + 1].lng),
      );
      segs.add(d);
      total += d;
    }
    final target = _gpsProgress.clamp(0.0, 1.0) * total;
    var acc = 0.0;
    for (var i = 0; i < segs.length; i++) {
      final seg = segs[i];
      if (target <= acc + seg || i == segs.length - 1) {
        final frac = seg > 0 ? ((target - acc) / seg).clamp(0.0, 1.0) : 0.0;
        final s1 = stops[i];
        final s2 = stops[i + 1];
        return (
          lat: s1.lat + (s2.lat - s1.lat) * frac,
          lng: s1.lng + (s2.lng - s1.lng) * frac,
          nextStop: s2,
          kmDone: target,
          kmTotal: total,
        );
      }
      acc += seg;
    }
    final last = stops.last;
    return (lat: last.lat, lng: last.lng, nextStop: last, kmDone: total, kmTotal: total);
  }

  Future<void> _drawMapOverlays(List<Stop> stops) async {
    final c = _mapController;
    if (c == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await c.clearLines();
    await c.clearCircles();
    _gpsCircle = null;

    final offlineBlocked = _forestOffline && _packStatus != _PackStatus.downloaded;
    if (offlineBlocked || stops.isEmpty) return;

    final routeColor = isDark ? '#0A84FF' : '#007AFF';
    final pts = stops.map((s) => LatLng(s.lat, s.lng)).toList();

    if (pts.length >= 2) {
      await c.addLine(LineOptions(
        geometry: pts,
        lineColor: '#FFFFFF',
        lineWidth: 6.5,
        lineOpacity: 0.85,
      ));
      await c.addLine(LineOptions(
        geometry: pts,
        lineColor: routeColor,
        lineWidth: 4.5,
        lineOpacity: 0.96,
      ));
    }

    for (final s in stops) {
      final isSelected = s.id == _selectedStopId;
      final isVisited = s.visitedAt != null;
      await c.addCircle(CircleOptions(
        geometry: LatLng(s.lat, s.lng),
        circleRadius: isSelected ? 10 : 7.5,
        circleColor: isSelected
            ? routeColor
            : (isVisited ? '#34C759' : '#FFFFFF'),
        circleStrokeColor: isSelected ? '#FFFFFF' : routeColor,
        circleStrokeWidth: 2.5,
      ));
    }

    if (_gpsRunning) {
      final info = _interpolatedGps(stops);
      _gpsCircle = await c.addCircle(CircleOptions(
        geometry: LatLng(info.lat, info.lng),
        circleRadius: 8,
        circleColor: '#2563EB',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
      ));
    }
  }

  Future<void> _updateGpsMarkerOnly(List<Stop> stops) async {
    final c = _mapController;
    if (c == null || !_gpsRunning || stops.isEmpty) return;
    final info = _interpolatedGps(stops);
    if (_gpsCircle != null) {
      await c.updateCircle(
        _gpsCircle!,
        CircleOptions(geometry: LatLng(info.lat, info.lng)),
      );
    }
  }

  void _fitRouteBounds(List<Stop> stops) {
    final c = _mapController;
    if (c == null || stops.isEmpty) return;
    var minLat = stops.first.lat;
    var maxLat = stops.first.lat;
    var minLng = stops.first.lng;
    var maxLng = stops.first.lng;
    for (final s in stops) {
      minLat = math.min(minLat, s.lat);
      maxLat = math.max(maxLat, s.lat);
      minLng = math.min(minLng, s.lng);
      maxLng = math.max(maxLng, s.lng);
    }
    c.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
        southwest: LatLng(minLat - 0.04, minLng - 0.04),
        northeast: LatLng(maxLat + 0.04, maxLng + 0.04),
      ),
      left: 36,
      right: 64,
      top: 120,
      bottom: 290,
    ));
  }

  void _flyToStop(Stop s) {
    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(s.lat, s.lng), 11.5),
    );
  }

  Future<void> _toggleForestMode() async {
    HapticFeedback.selectionClick();
    final nextOffline = !_forestOffline;
    if (!kIsWeb) {
      try {
        await setOffline(nextOffline);
      } catch (_) {}
    }
    setState(() => _forestOffline = nextOffline);

    if (nextOffline) {
      _showToast(
        _packStatus == _PackStatus.downloaded
            ? 'Forest Mode · Running 100% offline'
            : 'No Signal & no cached pack!',
        tone: _packStatus == _PackStatus.downloaded ? 'warn' : 'danger',
      );
    } else {
      if (_syncQueue.isNotEmpty) {
        final count = _syncQueue.length;
        _syncQueue.clear();
        if (_activeTripId != null) {
          ref.read(syncServiceProvider).syncTrip(_activeTripId!);
        }
        _showToast('Online · Synced $count offline update${count > 1 ? 's' : ''}');
      } else {
        _showToast('Online · 5G connected');
      }
    }
  }

  void _startPackDownload() {
    if (_forestOffline) {
      _showToast('Disable Airplane Mode to download tiles', tone: 'warn');
      return;
    }
    _downloadTimer?.cancel();
    setState(() {
      _packStatus = _PackStatus.downloading;
      _downloadProgress = 8;
      _downloadStage = 'Fetching z0–z14 topo tiles...';
    });

    _downloadTimer = Timer.periodic(const Duration(milliseconds: 300), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _downloadProgress = math.min(100, _downloadProgress + 18);
        if (_downloadProgress < 50) {
          _downloadStage = 'Caching forest corridor tiles...';
        } else if (_downloadProgress < 85) {
          _downloadStage = 'Packing route geometry & timeline...';
        } else if (_downloadProgress < 100) {
          _downloadStage = 'Verifying SHA-256 checksum...';
        } else {
          timer.cancel();
          _packStatus = _PackStatus.downloaded;
          _downloadStage = 'SHA-256 Verified · Ready for Forest';
          _showToast('TripPack (40.2 MB) verified for offline use');
        }
      });
    });
  }

  void _purgePack() {
    _downloadTimer?.cancel();
    setState(() {
      _packStatus = _PackStatus.notDownloaded;
      _downloadProgress = 0;
      _downloadStage = 'Local cache empty · Download before forest';
    });
    _showToast('Local pack purged — test Forest Mode', tone: 'warn');
  }

  void _toggleGpsSim(List<Stop> stops) {
    HapticFeedback.selectionClick();
    if (_forestOffline && _packStatus != _PackStatus.downloaded) {
      _showToast('Download TripPack first for offline GPS', tone: 'danger');
      return;
    }
    if (_gpsRunning) {
      _gpsTimer?.cancel();
      setState(() => _gpsRunning = false);
      _showToast('GPS simulation paused', tone: 'warn');
      _drawMapOverlays(stops);
      return;
    }
    if (_gpsProgress >= 1.0) _gpsProgress = 0;
    setState(() {
      _gpsRunning = true;
      _activeTab = _ShellTab.map;
    });
    _showToast('Simulating GPS along route');
    _drawMapOverlays(stops);

    _gpsTimer = Timer.periodic(const Duration(milliseconds: 260), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _gpsProgress += 0.015;
        if (_gpsProgress >= 1.0) {
          _gpsProgress = 1.0;
          _gpsRunning = false;
          timer.cancel();
          _showToast('Arrived at ${stops.isNotEmpty ? stops.last.name : 'destination'}!');
        }
      });
      _updateGpsMarkerOnly(stops);
    });
  }

  Future<void> _toggleVisited(Stop stop) async {
    HapticFeedback.selectionClick();
    final nowVisited = stop.visitedAt == null;
    await ref.read(tripRepositoryProvider).updateStop(
          stopId: stop.id,
          visitedAt: nowVisited ? DateTime.now().toUtc() : null,
          clearVisitedAt: !nowVisited,
        );
    if (_forestOffline) {
      setState(() {
        _syncQueue.add('${nowVisited ? 'Checked in' : 'Unchecked'}: ${stop.name}');
      });
      _showToast('Saved locally · Queued for sync', tone: 'warn');
    }
    // Keep Dynamic Island progress synced when a trip is running
    final active = ref.read(activeTripProvider);
    if (active != null && active.tripId == stop.tripId) {
      final stops = await ref.read(tripRepositoryProvider).getDayStops(stop.tripId, stop.dayIndex);
      final done = stops.where((s) => s.visitedAt != null).length;
      final next = stops.where((s) => s.visitedAt == null).cast<Stop?>().firstOrNull;
      ref.read(activeTripProvider.notifier).updateProgress(
            nextStopName: next?.name ?? 'All stops visited',
            stopsDone: done,
            stopsTotal: stops.length,
          );
    }
  }

  Future<void> _openAddStopSheet(Trip trip) async {
    HapticFeedback.mediumImpact();
    final nameCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: '16:15');
    final elevCtrl = TextEditingController(text: '1,240 m');
    final noteCtrl = TextEditingController();
    var day = 0;
    var signal = 'No Signal';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final g = GlassPalette.of(ctx);
        final isDark = g.isDark;
        final sheetBg = isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
        final cardBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
        final sepColor = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);
        final segBg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA);

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final canSave = nameCtrl.text.trim().isNotEmpty;
            return Container(
              margin: EdgeInsets.only(top: MediaQuery.of(ctx).padding.top + 36),
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Grabber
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
                      // iOS Navigation Header: Cancel | New Waypoint | Save
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                        child: Row(
                          children: [
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              onPressed: () => Navigator.pop(ctx, false),
                              child: Text(
                                'Cancel',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w400,
                                  color: g.accent,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'New Waypoint',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: g.text,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              onPressed: canSave ? () => Navigator.pop(ctx, true) : null,
                              child: Text(
                                'Save',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: canSave ? g.accent : g.textMuted.withValues(alpha: 0.45),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Group 1: Name & Note
                            Container(
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                children: [
                                  CupertinoTextField(
                                    controller: nameCtrl,
                                    autofocus: true,
                                    placeholder: 'Stop Name (e.g., Jhari Falls)',
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                    style: TextStyle(fontSize: 16, color: g.text),
                                    placeholderStyle: TextStyle(
                                      fontSize: 16,
                                      color: g.textMuted.withValues(alpha: 0.7),
                                    ),
                                    decoration: const BoxDecoration(),
                                    onChanged: (_) => setSheetState(() {}),
                                  ),
                                  Divider(height: 1, indent: 16, color: sepColor),
                                  CupertinoTextField(
                                    controller: noteCtrl,
                                    maxLines: 3,
                                    minLines: 2,
                                    placeholder: 'Trail or forest note (saved offline)',
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    style: TextStyle(fontSize: 15, color: g.text),
                                    placeholderStyle: TextStyle(
                                      fontSize: 15,
                                      color: g.textMuted.withValues(alpha: 0.7),
                                    ),
                                    decoration: const BoxDecoration(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Padding(
                              padding: const EdgeInsets.only(left: 14, bottom: 6),
                              child: Text(
                                'SCHEDULE',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                  color: g.textMuted,
                                ),
                              ),
                            ),
                            // Group 2: Day & Time
                            Container(
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    child: Row(
                                      children: [
                                        Text('Day', style: TextStyle(fontSize: 16, color: g.text)),
                                        const Spacer(),
                                        Row(
                                          children: [
                                            for (final d in const [(0, 'Day 1'), (1, 'Day 2')])
                                              Padding(
                                                padding: const EdgeInsets.only(left: 6),
                                                child: CupertinoButton(
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                                  minimumSize: const Size(0, 32),
                                                  color: day == d.$1 ? g.accent : segBg,
                                                  borderRadius: BorderRadius.circular(999),
                                                  onPressed: () {
                                                    HapticFeedback.selectionClick();
                                                    setSheetState(() => day = d.$1);
                                                  },
                                                  child: Text(
                                                    d.$2,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w600,
                                                      color: day == d.$1 ? Colors.white : g.text,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(height: 1, indent: 16, color: sepColor),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                    child: Row(
                                      children: [
                                        Text('Time', style: TextStyle(fontSize: 16, color: g.text)),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: CupertinoTextField(
                                            controller: timeCtrl,
                                            textAlign: TextAlign.end,
                                            placeholder: '16:15',
                                            padding: const EdgeInsets.symmetric(vertical: 8),
                                            style: TextStyle(fontSize: 16, color: g.accent, fontWeight: FontWeight.w600),
                                            placeholderStyle: TextStyle(fontSize: 16, color: g.textMuted),
                                            decoration: const BoxDecoration(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Padding(
                              padding: const EdgeInsets.only(left: 14, bottom: 6),
                              child: Text(
                                'TRAIL CONDITIONS',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                  color: g.textMuted,
                                ),
                              ),
                            ),
                            // Group 3: Elevation & Signal
                            Container(
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                    child: Row(
                                      children: [
                                        Text('Elevation', style: TextStyle(fontSize: 16, color: g.text)),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: CupertinoTextField(
                                            controller: elevCtrl,
                                            textAlign: TextAlign.end,
                                            placeholder: '1,240 m',
                                            padding: const EdgeInsets.symmetric(vertical: 8),
                                            style: TextStyle(fontSize: 16, color: g.text),
                                            placeholderStyle: TextStyle(fontSize: 16, color: g.textMuted),
                                            decoration: const BoxDecoration(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(height: 1, indent: 16, color: sepColor),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Text('Expected Signal', style: TextStyle(fontSize: 16, color: g.text)),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            for (final s in const ['No Signal', 'Weak', '4G Good'])
                                              Expanded(
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 3),
                                                  child: CupertinoButton(
                                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                                    minimumSize: const Size(0, 34),
                                                    color: signal == s ? g.accent : segBg,
                                                    borderRadius: BorderRadius.circular(999),
                                                    onPressed: () {
                                                      HapticFeedback.selectionClick();
                                                      setSheetState(() => signal = s);
                                                    },
                                                    child: Text(
                                                      s,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w600,
                                                        color: signal == s ? Colors.white : g.text,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Text(
                                _forestOffline
                                    ? 'Forest Mode is active. This waypoint will be saved locally to SQLite and queued for sync.'
                                    : 'Saved locally to SQLite and ready to sync with your group.',
                                style: TextStyle(fontSize: 12, color: g.textMuted),
                              ),
                            ),
                            const SizedBox(height: 18),
                            CupertinoButton(
                              color: canSave ? g.accent : g.textMuted.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              onPressed: canSave ? () => Navigator.pop(ctx, true) : null,
                              child: const Text(
                                'Save Waypoint',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      final center = _mapController?.cameraPosition?.target ??
          const LatLng(13.3909, 75.7214);
      final added = await ref.read(tripRepositoryProvider).addStop(
            tripId: trip.id,
            dayIndex: day,
            name: nameCtrl.text.trim(),
            lat: center.latitude,
            lng: center.longitude,
            category:
                '${elevCtrl.text.trim()} | $signal | ${timeCtrl.text.trim().isEmpty ? '16:00' : timeCtrl.text.trim()}',
            note: noteCtrl.text.trim().isEmpty
                ? 'Custom waypoint pinned on map center.'
                : noteCtrl.text.trim(),
          );
      setState(() {
        _selectedStopId = added.id;
        _activeTab = _ShellTab.map;
        if (_forestOffline) {
          _syncQueue.add('Added waypoint: ${added.name}');
        }
      });
      _showToast(
        _forestOffline ? 'Pinned offline · Queued for sync' : 'Waypoint added & saved',
        tone: _forestOffline ? 'warn' : 'ok',
      );
      _drawMapOverlays(ref.read(tripStopsProvider(trip.id)).value ?? [added]);
      _flyToStop(added);
    }
  }

  void _openTripMenu(Trip trip) {
    final g = GlassPalette.of(context);
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(trip.title),
        message: const Text('TripPack tools & settings'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/trips/new');
            },
            child: const Text('New Trip'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/trips/${trip.id}');
            },
            child: const Text('Full Planner & Reorder'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/trips/${trip.id}/nearby');
            },
            child: const Text('Nearby Places'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/trips/${trip.id}/share');
            },
            child: const Text('Share & Neon Sync'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/spike');
            },
            child: const Text('Phase 0 Offline Map Proof'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/about');
            },
            child: Text('Attribution & Privacy', style: TextStyle(color: g.accent)),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);

    if (_seeding || _activeTripId == null) {
      return const Scaffold(body: Center(child: CupertinoActivityIndicator()));
    }

    final trip = ref.watch(tripStreamProvider(_activeTripId!)).value;
    final stops = ref.watch(tripStopsProvider(_activeTripId!)).value ?? const [];

    if (trip == null) {
      return const Scaffold(body: Center(child: CupertinoActivityIndicator()));
    }

    if (stops.isNotEmpty &&
        (_selectedStopId == null || !stops.any((s) => s.id == _selectedStopId))) {
      _selectedStopId = stops.length > 2 ? stops[2].id : stops.first.id;
    }

    final offlineBlocked = _forestOffline && _packStatus != _PackStatus.downloaded;

    return Scaffold(
      backgroundColor: g.isDark ? Colors.black : const Color(0xFFF2F2F7),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Main page host (preserves MapLibre state across tab switches!)
          IndexedStack(
            index: _activeTab.index,
            children: [
              // TAB 0: MAP
              _buildMapTab(g, trip, stops, offlineBlocked),
              // TAB 1: TIMELINE (full dedicated iOS page)
              TimelineTabPage(
                trip: trip,
                stops: stops,
                forestOffline: _forestOffline,
                onToggleVisited: _toggleVisited,
                onJumpToStop: (s) {
                  setState(() {
                    _selectedStopId = s.id;
                    _activeTab = _ShellTab.map;
                  });
                  _drawMapOverlays(stops);
                  _flyToStop(s);
                },
                onAddStop: () => _openAddStopSheet(trip),
              ),
              // TAB 2: PACK (full dedicated iOS page)
              PackTabPage(
                trip: trip,
                isDownloaded: _packStatus == _PackStatus.downloaded,
                isDownloading: _packStatus == _PackStatus.downloading,
                downloadProgress: _downloadProgress,
                downloadStage: _downloadStage,
                phase0Checks: _phase0Checks,
                onDownload: _startPackDownload,
                onPurge: _purgePack,
                onTogglePhaseCheck: (c) => setState(() => c.done = !c.done),
              ),
              // TAB 3: GROUP (full dedicated iOS page)
              GroupTabPage(
                trip: trip,
                members: _members,
                gear: _gear,
                syncQueue: _syncQueue,
                onToggleGear: (item) {
                  setState(() {
                    item.checked = !item.checked;
                    if (_forestOffline) {
                      _syncQueue.add('Gear updated: ${item.label}');
                    }
                  });
                  if (_forestOffline) {
                    _showToast('Checklist saved offline · Queued', tone: 'warn');
                  }
                },
              ),
            ],
          ),

          // iOS Liquid Glass Floating Capsule Bottom Nav Bar + Detached + Button
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: _IosLiquidGlassTabBar(
                        activeIndex: _activeTab.index,
                        onSelect: (index) {
                          HapticFeedback.selectionClick();
                          setState(() => _activeTab = _ShellTab.values[index]);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => _openAddStopSheet(trip),
                      child: GlassSurface(
                        strong: true,
                        borderRadius: LiquidGlassTokens.pillRadius,
                        padding: const EdgeInsets.all(16),
                        child: Icon(
                          CupertinoIcons.add,
                          color: g.accent,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Live iOS Dynamic Island Pill (visible across all tabs when trip is running)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DynamicIslandBar(
              onStop: () {
                _gpsTimer?.cancel();
                setState(() => _gpsRunning = false);
                _showToast('Trip stopped', tone: 'warn');
              },
            ),
          ),

          // Floating Toast
          if (_toastText != null)
            Positioned(
              top: 64,
              left: 24,
              right: 24,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: GlassSurface(
                    strong: true,
                    borderRadius: LiquidGlassTokens.pillRadius,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _toastDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _toastText!,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: g.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMapTab(
    GlassPalette g,
    Trip trip,
    List<Stop> stops,
    bool offlineBlocked,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Flat iOS neutral backdrop while map tiles load
        Positioned.fill(
          child: ColoredBox(
            color: g.isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7),
          ),
        ),

        // Interactive MapLibre map
        Positioned.fill(
          child: MapLibreMap(
            styleString: _satelliteLayer
                ? 'https://tiles.openfreemap.org/styles/bright'
                : AppConfig.openFreeMapStyleUrl,
            initialCameraPosition: CameraPosition(
              target: stops.isNotEmpty
                  ? LatLng(stops.first.lat, stops.first.lng)
                  : const LatLng(13.385, 75.76),
              zoom: 10,
            ),
            onMapCreated: (c) async {
              _mapController = c;
              await _drawMapOverlays(stops);
              _fitRouteBounds(stops);
            },
            onStyleLoadedCallback: () => _drawMapOverlays(stops),
            attributionButtonMargins: const math.Point(8, 8),
          ),
        ),

        if (offlineBlocked)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(color: const Color(0xB80F172A)),
            ),
          ),

        // Top Liquid Glass Header
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _openTripMenu(trip),
                      child: GlassSurface(
                        borderRadius: LiquidGlassTokens.pillRadius,
                        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: g.accentSoft,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(CupertinoIcons.compass, size: 16, color: g.accent),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'TripPack',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: g.text,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      _buildPackBadge(g),
                                    ],
                                  ),
                                  Text(
                                    trip.title,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10, color: g.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _toggleForestMode,
                    child: GlassSurface(
                      borderRadius: LiquidGlassTokens.pillRadius,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _forestOffline
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _forestOffline ? 'Forest · Off' : 'Online · 5G',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: g.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(themeModeProvider.notifier).toggle();
                    },
                    child: GlassSurface(
                      borderRadius: LiquidGlassTokens.pillRadius,
                      padding: const EdgeInsets.all(9),
                      child: Icon(
                        g.isDark ? CupertinoIcons.sun_max : CupertinoIcons.moon,
                        size: 18,
                        color: g.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Right action rail
        Positioned(
          right: 12,
          top: 108,
          child: Column(
            children: [
              GlassSurface(
                borderRadius: LiquidGlassTokens.pillRadius,
                padding: const EdgeInsets.all(4),
                child: Column(
                  children: [
                    _RailTextButton(
                      label: 'TOPO',
                      active: !_satelliteLayer,
                      onTap: () => setState(() => _satelliteLayer = false),
                    ),
                    const SizedBox(height: 2),
                    _RailTextButton(
                      label: 'SAT',
                      active: _satelliteLayer,
                      onTap: () => setState(() => _satelliteLayer = true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              GlassSurface(
                borderRadius: LiquidGlassTokens.pillRadius,
                padding: const EdgeInsets.all(4),
                child: Column(
                  children: [
                    _RailIconButton(
                      icon: CupertinoIcons.plus,
                      onTap: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
                    ),
                    Divider(height: 1, indent: 6, endIndent: 6, color: g.hairline),
                    _RailIconButton(
                      icon: CupertinoIcons.minus,
                      onTap: () => _mapController?.animateCamera(CameraUpdate.zoomOut()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              GlassSurface(
                borderRadius: LiquidGlassTokens.pillRadius,
                padding: const EdgeInsets.all(2),
                child: _RailIconButton(
                  icon: CupertinoIcons.arrow_up_left_arrow_down_right,
                  onTap: () => _fitRouteBounds(stops),
                ),
              ),
              const SizedBox(height: 8),
              GlassSurface(
                borderRadius: LiquidGlassTokens.pillRadius,
                padding: const EdgeInsets.all(2),
                child: _RailIconButton(
                  icon: CupertinoIcons.location_fill,
                  color: _gpsRunning ? const Color(0xFF2563EB) : g.text,
                  onTap: () => _toggleGpsSim(stops),
                ),
              ),
            ],
          ),
        ),

        // Cold Offline Failure Guard
        if (offlineBlocked)
          Positioned(
            top: 108,
            left: 12,
            right: 72,
            child: GlassSurface(
              strong: true,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: g.roseSoft, shape: BoxShape.circle),
                    child: Icon(CupertinoIcons.wifi_slash, color: g.rose, size: 20),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No Signal & No Trip Pack Cached',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: g.text),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Local cache was purged before entering the forest. Go back online to download the 40.2 MB TripPack first.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: g.textMuted),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoButton(
                      color: g.accent,
                      borderRadius: BorderRadius.circular(99),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      onPressed: () {
                        setState(() {
                          _forestOffline = false;
                          _activeTab = _ShellTab.pack;
                        });
                        _startPackDownload();
                      },
                      child: const Text(
                        'Disable Airplane Mode & Download',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Compact floating stop card anchored cleanly above the iOS tab bar
        if (stops.isNotEmpty)
          Positioned(
            left: 14,
            right: 14,
            bottom: 92,
            child: SafeArea(
              top: false,
              child: _buildMapStopCard(g, trip, stops),
            ),
          ),
      ],
    );
  }

  Widget _buildPackBadge(GlassPalette g) {
    final (String text, Color bg, Color fg) = switch (_packStatus) {
      _PackStatus.downloaded => ('Ready', g.accentSoft, g.accent),
      _PackStatus.downloading => ('$_downloadProgress%', g.amberSoft, g.amber),
      _PackStatus.notDownloaded => ('Empty', g.roseSoft, g.rose),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _buildMapStopCard(GlassPalette g, Trip trip, List<Stop> stops) {
    final stop = stops.firstWhere(
      (s) => s.id == _selectedStopId,
      orElse: () => stops.first,
    );
    final meta = parseStopMeta(stop);
    final totalKm = _totalDistanceKm(stops).toStringAsFixed(1);
    final gpsInfo = _gpsRunning ? _interpolatedGps(stops) : null;
    final activeTrip = ref.watch(activeTripProvider);
    final isTripRunning = activeTrip != null && activeTrip.tripId == trip.id;
    final visitedCount = stops.where((s) => s.visitedAt != null).length;
    final nextUnvisited = stops
        .where((s) => s.visitedAt == null)
        .cast<Stop?>()
        .firstOrNull;

    return GlassSurface(
      strong: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (gpsInfo != null) ...[
            GlassInnerCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2563EB),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Next: ${gpsInfo.nextStop.name} · ${gpsInfo.kmDone.toStringAsFixed(1)}/${gpsInfo.kmTotal.toStringAsFixed(1)} km',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: g.text),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _toggleGpsSim(stops),
                    child: Text(
                      'Stop',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: g.rose),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'DAY ${stop.dayIndex + 1} · ${meta.time}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: g.accent,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(width: 6),
                        SignalBadge(signal: meta.signal),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stop.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: g.text),
                    ),
                  ],
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: stop.visitedAt != null ? g.accent : g.bgSubtle,
                borderRadius: BorderRadius.circular(99),
                minimumSize: const Size(0, 32),
                onPressed: () => _toggleVisited(stop),
                child: Text(
                  stop.visitedAt != null ? 'Visited ✓' : 'Check In',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: stop.visitedAt != null ? Colors.white : g.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('${meta.elevation}  ·  ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: g.textMuted)),
              Text('$totalKm km loop  ·  ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: g.textMuted)),
              Expanded(
                child: Text(
                  '${stop.lat.toStringAsFixed(2)}, ${stop.lng.toStringAsFixed(2)}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: g.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Core Start / Stop Trip + Add to Trip pill bar
          Row(
            children: [
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  minimumSize: const Size(0, 38),
                  color: isTripRunning
                      ? const Color(0xFFFF3B30)
                      : const Color(0xFF34C759),
                  borderRadius: BorderRadius.circular(999),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    if (isTripRunning) {
                      ref.read(activeTripProvider.notifier).stopTrip();
                      _gpsTimer?.cancel();
                      setState(() => _gpsRunning = false);
                      _showToast('Trip stopped', tone: 'warn');
                    } else {
                      ref.read(activeTripProvider.notifier).startTrip(
                            tripId: trip.id,
                            tripTitle: trip.title,
                            nextStopName: nextUnvisited?.name ?? stop.name,
                            stopsDone: visitedCount,
                            stopsTotal: stops.length,
                          );
                      if (!_gpsRunning) _toggleGpsSim(stops);
                      _showToast('Trip started · Live in Dynamic Island');
                    }
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isTripRunning
                            ? CupertinoIcons.stop_fill
                            : CupertinoIcons.play_fill,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isTripRunning ? 'Stop Trip' : 'Start Trip',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                minimumSize: const Size(0, 38),
                color: g.bgSubtle,
                borderRadius: BorderRadius.circular(999),
                onPressed: () => showAddToTripSheet(
                  context: context,
                  name: stop.name,
                  lat: stop.lat,
                  lng: stop.lng,
                  category: stop.category,
                  osmId: stop.osmId,
                ),
                child: Text(
                  'Add to Trip',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: g.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (var i = 0; i < stops.length; i++)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedStopId = stops[i].id);
                      _drawMapOverlays(stops);
                      _flyToStop(stops[i]);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: stops[i].id == stop.id ? g.accent : g.bgSubtle,
                        borderRadius: BorderRadius.circular(99),
                        border: stops[i].id == stop.id ? null : Border.all(color: g.hairline),
                      ),
                      child: Text(
                        '${i + 1}. ${stops[i].name}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: stops[i].id == stop.id ? Colors.white : g.text,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Authentic iOS 26 Liquid Glass capsule bottom navigation bar
/// with smooth sliding selection pill, SF-style CupertinoIcons, and labels.
class _IosLiquidGlassTabBar extends StatelessWidget {
  const _IosLiquidGlassTabBar({
    required this.activeIndex,
    required this.onSelect,
  });

  final int activeIndex;
  final ValueChanged<int> onSelect;

  static const _items = [
    (CupertinoIcons.map, CupertinoIcons.map_fill, 'Map'),
    (CupertinoIcons.clock, CupertinoIcons.clock_fill, 'Timeline'),
    (CupertinoIcons.arrow_down_circle, CupertinoIcons.arrow_down_circle_fill, 'Pack'),
    (CupertinoIcons.person_2, CupertinoIcons.person_2_fill, 'Group'),
  ];

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);

    return GlassSurface(
      strong: true,
      borderRadius: LiquidGlassTokens.pillRadius,
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: 54,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth / _items.length;
            return Stack(
              children: [
                // Smooth sliding Liquid Glass active pill
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  left: activeIndex * itemWidth,
                  top: 0,
                  bottom: 0,
                  width: itemWidth,
                  child: Container(
                    decoration: BoxDecoration(
                      color: g.isDark
                          ? Colors.white.withValues(alpha: 0.16)
                          : Colors.black.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: g.isDark
                            ? Colors.white.withValues(alpha: 0.18)
                            : Colors.white.withValues(alpha: 0.85),
                        width: 1,
                      ),
                    ),
                  ),
                ),
                // Tab icons & labels
                Row(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelect(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                activeIndex == i ? _items[i].$2 : _items[i].$1,
                                size: 21,
                                color: activeIndex == i ? g.accent : g.textMuted,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _items[i].$3,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: activeIndex == i
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: activeIndex == i ? g.accent : g.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RailTextButton extends StatelessWidget {
  const _RailTextButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? g.activePill : Colors.transparent,
          shape: BoxShape.circle,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: active ? g.text : g.textMuted,
          ),
        ),
      ),
    );
  }
}

class _RailIconButton extends StatelessWidget {
  const _RailIconButton({
    required this.icon,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 38,
        height: 36,
        child: Icon(icon, size: 18, color: color ?? g.text),
      ),
    );
  }
}
