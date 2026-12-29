import 'dart:collection';
import 'package:flutter/foundation.dart';

/// Lightweight local crash/error logger for beta diagnostics.
/// Keeps errors on-device (no PII, no GPS coordinates, no secrets).
class CrashLogger {
  CrashLogger._();

  static final ListQueue<String> _recent = ListQueue<String>(50);

  static void record(Object error, StackTrace? stack, {String? context}) {
    final ts = DateTime.now().toIso8601String();
    final prefix = context != null ? '[$context] ' : '';
    final entry = '$ts $prefix${error.runtimeType}: $error';
    if (_recent.length >= 50) _recent.removeFirst();
    _recent.addLast(entry);
    debugPrint('TripPack Error: $entry');
  }

  static List<String> get recentEntries => List.unmodifiable(_recent);
}
