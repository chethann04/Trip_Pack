/// Sync conflict resolution: newest server-received change wins per record.
/// Soft deletes are preserved when their timestamp is newer or equal.
class SyncVersionedRecord {
  const SyncVersionedRecord({
    required this.id,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

/// Returns true if [incoming] should overwrite [local].
bool shouldApplyRemote(
  SyncVersionedRecord? local,
  SyncVersionedRecord incoming,
) {
  if (local == null) return true;
  if (incoming.updatedAt.isAfter(local.updatedAt)) return true;
  if (incoming.updatedAt.isAtSameMomentAs(local.updatedAt)) {
    // Prefer soft-delete tombstone on exact tie so deletes are never lost.
    if (incoming.deletedAt != null && local.deletedAt == null) return true;
  }
  return false;
}

/// Merges two lists of records by ID using newest-wins semantics.
List<T> mergeByNewest<T extends SyncVersionedRecord>({
  required List<T> local,
  required List<T> remote,
}) {
  final map = <String, T>{for (final item in local) item.id: item};
  for (final r in remote) {
    if (shouldApplyRemote(map[r.id], r)) {
      map[r.id] = r;
    }
  }
  return map.values.toList();
}
