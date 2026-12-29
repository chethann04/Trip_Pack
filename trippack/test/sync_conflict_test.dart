import 'package:flutter_test/flutter_test.dart';
import 'package:trippack/core/utils/sync_conflict.dart';

void main() {
  test('newest updated_at wins on conflict', () {
    final t1 = DateTime.utc(2026, 12, 29, 10, 0);
    final t2 = DateTime.utc(2026, 12, 29, 10, 5);

    final local = SyncVersionedRecord(id: 's1', updatedAt: t1);
    final remoteNewer = SyncVersionedRecord(id: 's1', updatedAt: t2);
    final remoteOlder = SyncVersionedRecord(
      id: 's1',
      updatedAt: t1.subtract(const Duration(minutes: 1)),
    );

    expect(shouldApplyRemote(local, remoteNewer), isTrue);
    expect(shouldApplyRemote(local, remoteOlder), isFalse);
  });

  test('soft delete wins on exact timestamp tie', () {
    final t = DateTime.utc(2026, 12, 29, 12, 0);
    final local = SyncVersionedRecord(id: 's1', updatedAt: t);
    final remoteDelete = SyncVersionedRecord(id: 's1', updatedAt: t, deletedAt: t);

    expect(shouldApplyRemote(local, remoteDelete), isTrue);
  });

  test('mergeByNewest combines records from both devices', () {
    final t1 = DateTime.utc(2026, 12, 29, 9, 0);
    final t2 = DateTime.utc(2026, 12, 29, 9, 30);

    final merged = mergeByNewest(
      local: [
        SyncVersionedRecord(id: 'a', updatedAt: t2),
        SyncVersionedRecord(id: 'b', updatedAt: t1),
      ],
      remote: [
        SyncVersionedRecord(id: 'a', updatedAt: t1),
        SyncVersionedRecord(id: 'c', updatedAt: t2),
      ],
    );

    final byId = {for (final r in merged) r.id: r};
    expect(byId.length, 3);
    expect(byId['a']!.updatedAt, t2);
    expect(byId['c']!.updatedAt, t2);
  });
}
