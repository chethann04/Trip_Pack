import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/connectivity_provider.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/offline_status.dart';

class ShareScreen extends ConsumerStatefulWidget {
  const ShareScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends ConsumerState<ShareScreen> {
  bool _syncing = false;
  String? _syncStatus;

  Future<void> _syncNow() async {
    final isOnline = ref.read(isOnlineProvider).value ?? true;
    if (!isOnline) {
      setState(() => _syncStatus = 'Offline — changes stay queued until you reconnect.');
      return;
    }
    setState(() {
      _syncing = true;
      _syncStatus = null;
    });
    final res = await ref.read(syncServiceProvider).syncTrip(widget.tripId);
    if (mounted) {
      setState(() {
        _syncing = false;
        _syncStatus = res.error ??
            'Synced ✓ (${res.pushed} pushed, ${res.pulled} updated)';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripStreamProvider(widget.tripId)).value;
    final members = ref.watch(tripMembersProvider(widget.tripId)).value ?? const [];
    final pending = ref.watch(pendingOutboxCountProvider).value ?? 0;

    if (trip == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Share')),
        body: const StateMessage(icon: Icons.search_off, title: 'Trip not found'),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Share & group sync')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.s16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Invite code', style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: AppTokens.s4),
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          trip.inviteCode,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy code',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: trip.inviteCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Invite code copied')),
                          );
                        },
                        icon: const Icon(Icons.copy),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s8),
                  OutlinedButton.icon(
                    onPressed: () => ref
                        .read(tripRepositoryProvider)
                        .regenerateInviteCode(trip.id),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Revoke & generate new code'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sync status', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppTokens.s4),
                  Text(
                    '$pending pending local change(s) in outbox',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_syncStatus != null) ...[
                    const SizedBox(height: AppTokens.s8),
                    Text(_syncStatus!),
                  ],
                  const SizedBox(height: AppTokens.s12),
                  FilledButton.icon(
                    onPressed: _syncing ? null : _syncNow,
                    icon: _syncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          Text('Members (${members.length})',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppTokens.s8),
          ...members.map(
            (m) => Card(
              margin: const EdgeInsets.only(bottom: AppTokens.s8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(m.displayName),
                subtitle: Text(m.role),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
