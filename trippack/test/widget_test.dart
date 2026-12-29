import 'package:flutter_test/flutter_test.dart';
import 'package:trippack/core/utils/offline_status.dart';
import 'package:flutter/material.dart';
import 'package:trippack/core/theme/app_theme.dart';

void main() {
  testWidgets('StatusChip renders icon and label text for every state', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              StatusChip(kind: PackStatusKind.notSaved),
              StatusChip(kind: PackStatusKind.downloading, downloadingDone: 2, downloadingTotal: 3),
              StatusChip(kind: PackStatusKind.readyOffline),
              StatusChip(kind: PackStatusKind.outdated),
              StatusChip(kind: PackStatusKind.offline),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Not saved for offline'), findsOneWidget);
    expect(find.text('Downloading 2 of 3'), findsOneWidget);
    expect(find.text('Ready offline ✓'), findsOneWidget);
    expect(find.text('Route outdated · Update when online'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
  });
}
