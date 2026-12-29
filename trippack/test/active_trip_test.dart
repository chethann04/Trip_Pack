import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippack/core/providers/active_trip_provider.dart';

void main() {
  test('ActiveTripNotifier starts, updates progress, formats elapsed, and stops', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(activeTripProvider), isNull);

    final notifier = container.read(activeTripProvider.notifier);
    notifier.startTrip(
      tripId: 't1',
      tripTitle: 'Chikmagalur Loop',
      nextStopName: 'Mullayanagiri Peak',
      stopsDone: 2,
      stopsTotal: 5,
    );

    final started = container.read(activeTripProvider);
    expect(started, isNotNull);
    expect(started!.tripTitle, 'Chikmagalur Loop');
    expect(started.nextStopName, 'Mullayanagiri Peak');
    expect(started.stopsDone, 2);
    expect(started.stopsTotal, 5);
    expect(started.formattedElapsed, '00:00');

    notifier.updateProgress(
      nextStopName: 'Baba Budangiri',
      stopsDone: 3,
      stopsTotal: 5,
    );

    final updated = container.read(activeTripProvider);
    expect(updated!.nextStopName, 'Baba Budangiri');
    expect(updated.stopsDone, 3);

    notifier.stopTrip();
    expect(container.read(activeTripProvider), isNull);
  });
}
