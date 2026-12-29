/// Pure Dart timeline calculation (runs 100% offline from stored leg times).
class TimelineEntry {
  const TimelineEntry({
    required this.stopId,
    required this.arrival,
    required this.departure,
    required this.legDurationSeconds,
    required this.legDistanceMeters,
  });

  final String stopId;
  final DateTime arrival;
  final DateTime departure;
  final double legDurationSeconds;
  final double legDistanceMeters;
}

class TimelineStopInput {
  const TimelineStopInput({
    required this.id,
    required this.visitMinutes,
    this.skipped = false,
  });

  final String id;
  final int visitMinutes;
  final bool skipped;
}

class TimelineLegInput {
  const TimelineLegInput({
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final double distanceMeters;
  final double durationSeconds;
}

/// Computes arrival and departure times for each stop in a day.
///
/// [dayDate] is yyyy-MM-dd, [dayStartTime] is HH:mm (24h).
/// [legs] has length `stops.length - 1` when a route is available.
List<TimelineEntry> computeDayTimeline({
  required String dayDate,
  required String dayStartTime,
  required List<TimelineStopInput> stops,
  required List<TimelineLegInput> legs,
}) {
  if (stops.isEmpty) return const [];

  final dateParts = dayDate.split('-');
  final year = dateParts.isNotEmpty ? int.tryParse(dateParts[0]) ?? 2026 : 2026;
  final month = dateParts.length > 1 ? int.tryParse(dateParts[1]) ?? 1 : 1;
  final day = dateParts.length > 2 ? int.tryParse(dateParts[2]) ?? 1 : 1;

  final timeParts = dayStartTime.split(':');
  final startHour = timeParts.isNotEmpty ? int.tryParse(timeParts[0]) ?? 9 : 9;
  final startMinute = timeParts.length > 1 ? int.tryParse(timeParts[1]) ?? 0 : 0;

  var cursor = DateTime(year, month, day, startHour, startMinute);
  final entries = <TimelineEntry>[];

  for (var i = 0; i < stops.length; i++) {
    final stop = stops[i];
    var legDist = 0.0;
    var legDur = 0.0;

    if (i > 0 && i - 1 < legs.length) {
      legDist = legs[i - 1].distanceMeters;
      legDur = legs[i - 1].durationSeconds;
      cursor = cursor.add(Duration(seconds: legDur.round()));
    }

    final arrival = cursor;
    final visit = stop.skipped ? 0 : stop.visitMinutes.clamp(0, 1440);
    final departure = arrival.add(Duration(minutes: visit));
    cursor = departure;

    entries.add(TimelineEntry(
      stopId: stop.id,
      arrival: arrival,
      departure: departure,
      legDurationSeconds: legDur,
      legDistanceMeters: legDist,
    ));
  }

  return entries;
}

String formatDistanceKm(double meters) {
  if (meters <= 0) return '0 km';
  if (meters < 1000) return '${meters.round()} m';
  final km = meters / 1000;
  return km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
}

String formatDuration(double seconds) {
  if (seconds <= 0) return '0 min';
  final totalMinutes = (seconds / 60).round();
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '$minutes min';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

String formatClockTime(DateTime dt) {
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$h:$m';
}
