import 'package:flutter/material.dart';
import '../theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/data_providers.dart';
import '../data/db/app_database.dart';
import '../data/sync/sync_signals.dart';
import '../data/sync/sync_status.dart';
import '../theme/app_colors.dart';

/// Small honest-freshness pill: invisible when everything is synced; otherwise
/// "Offline · synced 3 h ago", "2 changes waiting", "Sync issue". Never blocks content.
class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncStatusProvider);
    if (!s.needsAttention) return const SizedBox.shrink();
    final synced = s.lastSyncedAt == null ? '' : ' · synced ${formatAgo(s.lastSyncedAt)}';

    final (IconData icon, Color color, String text) = switch (s) {
      SyncStatus(failed: > 0) => (Icons.error_outline_rounded, context.ewuColors.warning, 'Sync issue · tap'),
      SyncStatus(online: false) => (
          Icons.cloud_off_rounded,
          context.ewuColors.textSecondary,
          s.pending > 0
              ? 'Offline · ${s.pending} change${s.pending == 1 ? '' : 's'} waiting'
              : 'Offline$synced'
        ),
      SyncStatus(pending: > 0) => (
          Icons.cloud_upload_outlined,
          context.ewuColors.textSecondary,
          '${s.pending} change${s.pending == 1 ? '' : 's'} waiting'
        ),
      _ => (Icons.sync_problem_rounded, context.ewuColors.textSecondary, 'Couldn\'t refresh$synced'),
    };

    return Semantics(
      button: true,
      label: text,
      child: GestureDetector(
        onTap: () => s.failed > 0 ? showSyncIssues(context) : SyncSignals.instance.request(reason: 'chip'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: context.ewuColors.textPrimary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (s.syncing)
              SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: color))
            else
              Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Lists writes the server rejected (e.g. "Couldn't enroll: section changed").
Future<void> showSyncIssues(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surfaceElevated,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => const _SyncIssuesSheet(),
  );
}

class _SyncIssuesSheet extends ConsumerWidget {
  const _SyncIssuesSheet();

  static String explain(String? reason) => switch (reason) {
        'section_changed' => 'The section\'s schedule changed before your request reached the server.',
        'section_not_found' => 'That section no longer exists.',
        'semester_closed' => 'Enrollment for that semester is closed.',
        'course_mismatch' => 'The section belongs to a different course.',
        null => 'The server did not accept this change.',
        _ => reason,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outbox = ref.watch(outboxProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: StreamBuilder<List<OutboxEntry>>(
          stream: outbox.watchFailed(),
          builder: (context, snap) {
            final items = snap.data ?? const <OutboxEntry>[];
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sync issues',
                  style: TextStyle(color: context.ewuColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('These changes were undone on this phone because the server refused them.',
                  style: TextStyle(color: context.ewuColors.textSecondary, fontSize: 13)),
              const SizedBox(height: 12),
              if (items.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Nothing here.', style: TextStyle(color: context.ewuColors.textMuted)),
                ),
              for (final e in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.undo_rounded, color: context.ewuColors.warning),
                  title: Text(e.label ?? 'Change', style: TextStyle(color: context.ewuColors.textPrimary)),
                  subtitle: Text(explain(e.lastError), style: TextStyle(color: context.ewuColors.textSecondary)),
                  trailing: IconButton(
                    tooltip: 'Dismiss',
                    icon: Icon(Icons.close_rounded, color: context.ewuColors.textMuted),
                    onPressed: () => outbox.dismissFailed(e.id),
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }
}
