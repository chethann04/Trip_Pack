import 'package:flutter_test/flutter_test.dart';
import 'package:trippack/core/utils/timeline_calculator.dart';

void main() {
  test('computes arrivals and departures from start time and leg durations', () {
    final result = computeDayTimeline(
      dayDate: '2026-12-30',
      dayStartTime: '09:00',
      stops: const [
        TimelineStopInput(id: 'a', visitMinutes: 60),
        TimelineStopInput(id: 'b', visitMinutes: 45),
        TimelineStopInput(id: 'c', visitMinutes: 30, skipped: true),
      ],
      legs: const [
        TimelineLegInput(distanceMeters: 15000, durationSeconds: 1800), // 30m
        TimelineLegInput(distanceMeters: 5200, durationSeconds: 600), // 10m
      ],
    );

    expect(result.length, 3);
    expect(formatClockTime(result[0].arrival), '09:00');
    expect(formatClockTime(result[0].departure), '10:00');
    expect(formatClockTime(result[1].arrival), '10:30');
    expect(formatClockTime(result[1].departure), '11:15');
    expect(formatClockTime(result[2].arrival), '11:25');
    // Skipped stop consumes 0 visit minutes
    expect(formatClockTime(result[2].departure), '11:25');
    expect(result[1].legDistanceMeters, 15000);
  });

  test('formats distances and durations cleanly', () {
    expect(formatDistanceKm(0), '0 km');
    expect(formatDistanceKm(450), '450 m');
    expect(formatDistanceKm(3450), '3.5 km');
    expect(formatDistanceKm(24600), '25 km');
    expect(formatDuration(0), '0 min');
    expect(formatDuration(900), '15 min');
    expect(formatDuration(3600), '1h');
    expect(formatDuration(5400), '1h 30m');
  });
}
