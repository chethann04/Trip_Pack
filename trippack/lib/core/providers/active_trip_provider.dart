import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live state for an actively running trip (drives the Dynamic Island pill
/// and Start / Stop Trip controls across the app).
class ActiveTripState {
  const ActiveTripState({
    required this.tripId,
    required this.tripTitle,
    required this.startedAt,
    required this.elapsed,
    required this.nextStopName,
    required this.stopsDone,
    required this.stopsTotal,
  });

  final String tripId;
  final String tripTitle;
  final DateTime startedAt;
  final Duration elapsed;
  final String nextStopName;
  final int stopsDone;
  final int stopsTotal;

  String get formattedElapsed {
    final totalSecs = elapsed.inSeconds;
    final h = totalSecs ~/ 3600;
    final m = (totalSecs % 3600) ~/ 60;
    final s = totalSecs % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  ActiveTripState copyWith({
    Duration? elapsed,
    String? nextStopName,
    int? stopsDone,
    int? stopsTotal,
  }) {
    return ActiveTripState(
      tripId: tripId,
      tripTitle: tripTitle,
      startedAt: startedAt,
      elapsed: elapsed ?? this.elapsed,
      nextStopName: nextStopName ?? this.nextStopName,
      stopsDone: stopsDone ?? this.stopsDone,
      stopsTotal: stopsTotal ?? this.stopsTotal,
    );
  }
}

class ActiveTripNotifier extends Notifier<ActiveTripState?> {
  Timer? _timer;

  @override
  ActiveTripState? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  void startTrip({
    required String tripId,
    required String tripTitle,
    required String nextStopName,
    required int stopsDone,
    required int stopsTotal,
  }) {
    _timer?.cancel();
    final now = DateTime.now();
    state = ActiveTripState(
      tripId: tripId,
      tripTitle: tripTitle,
      startedAt: now,
      elapsed: Duration.zero,
      nextStopName: nextStopName,
      stopsDone: stopsDone,
      stopsTotal: stopsTotal,
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = state;
      if (current == null) {
        _timer?.cancel();
        return;
      }
      state = current.copyWith(
        elapsed: DateTime.now().difference(current.startedAt),
      );
    });
  }

  void updateProgress({
    required String nextStopName,
    required int stopsDone,
    required int stopsTotal,
  }) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      nextStopName: nextStopName,
      stopsDone: stopsDone,
      stopsTotal: stopsTotal,
    );
  }

  void stopTrip() {
    _timer?.cancel();
    _timer = null;
    state = null;
  }
}

final activeTripProvider =
    NotifierProvider<ActiveTripNotifier, ActiveTripState?>(
  ActiveTripNotifier.new,
);
