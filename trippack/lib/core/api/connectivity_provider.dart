import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tracks whether the device currently reports any network transport.
/// Note: having Wi-Fi/cellular does not guarantee internet reachability;
/// actual HTTP calls still handle timeouts/errors gracefully.
final isOnlineProvider = StreamProvider<bool>((ref) {
  final connectivity = Connectivity();

  bool hasConnection(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  final controller = StreamController<bool>();

  connectivity.checkConnectivity().then((initial) {
    if (!controller.isClosed) controller.add(hasConnection(initial));
  });

  final sub = connectivity.onConnectivityChanged.listen((results) {
    if (!controller.isClosed) controller.add(hasConnection(results));
  });

  ref.onDispose(() {
    sub.cancel();
    controller.close();
  });

  return controller.stream.distinct();
});
