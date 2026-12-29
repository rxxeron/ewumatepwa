import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/repositories/notification_repository.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/services/fcm_service.dart';
import '../../../core/models/notification.dart' as model;
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/ewu_campus.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  void _open(model.Notification n) {
    if (!n.isRead) ref.read(notificationRepositoryProvider).markAsRead(n.id);
    ref.read(fcmServiceProvider).showNotificationPopup(n.title, n.body, n.payload?['url']?.toString());
  }

  void _markAllRead() {
    final user = ref.read(currentUserProvider);
    if (user != null) ref.read(notificationRepositoryProvider).markAllAsRead(user.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: 'Notifications',
        showBack: true,
        actions: [
          IconButton(
            icon: Icon(Icons.settings_rounded, color: c.textSecondary),
            tooltip: 'Class reminders',
            onPressed: () => context.push('/notifications/settings'),
          ),
        ],
      ),
      body: EwuRefresh(
        onRefresh: () async => ref.invalidate(userNotificationsProvider),
        child: ref.watch(userNotificationsProvider).when(
              data: _list,
              loading: () => const EwuLoading(),
              error: (e, _) => _message(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load your notifications',
                subtitle: 'Pull down to try again.',
              ),
            ),
      ),
    );
  }

  Widget _message({required IconData icon, required String title, required String subtitle}) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 90),
          EwuEmptyState(icon: icon, title: title, subtitle: subtitle),
        ],
      );

  Widget _list(List<model.Notification> all) {
    if (all.isEmpty) {
      return _message(
        icon: Icons.notifications_none_rounded,
        title: 'All caught up',
        subtitle: 'Room changes, cancelled classes and news will show here.',
      );
    }
    final now = DateTime.now();
    bool isToday(model.Notification n) => n.createdAt == null || DateUtils.isSameDay(n.createdAt!.toLocal(), now);
    final groups = [
      ('Today', all.where(isToday).toList()),
      ('Earlier', all.where((n) => !isToday(n)).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xxl),
      children: [
        for (final (i, (title, items)) in groups.indexed) ...[
          Row(
            children: [
              Expanded(child: Text(title, style: EwuText.headline(context.ewuColors.textPrimary))),
              if (i == 0 && all.any((n) => !n.isRead))
                TextButton(onPressed: _markAllRead, child: const Text('Mark all read'))
              else
                const SizedBox(height: 48),
            ],
          ),
          EwuGroup(
            margin: const EdgeInsets.only(bottom: EwuSpace.sm),
            children: [for (final n in items) _row(n, now)],
          ),
        ],
      ],
    );
  }

  static String _when(DateTime? at, DateTime now) {
    if (at == null) return 'Now';
    final d = at.toLocal();
    if (DateUtils.isSameDay(d, now)) return DateFormat('h:mm').format(d);
    return now.difference(d).inDays < 6 ? DateFormat('E').format(d) : DateFormat('d MMM').format(d);
  }

  Widget _row(model.Notification n, DateTime now) {
    final c = context.ewuColors;
    final (icon, color) = switch (n.type.toLowerCase()) {
      'update' || 'system' => (Icons.campaign_rounded, c.accent),
      'task' => (Icons.assignment_outlined, c.warning),
      'schedule' => (Icons.schedule_rounded, c.accent),
      _ => (Icons.notifications_none_rounded, c.accent),
    };
    return Dismissible(
      key: Key(n.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: EwuSpace.lg),
        color: c.errorTint,
        child: Icon(Icons.delete_outline_rounded, color: c.error),
      ),
      onDismissed: (_) => ref.read(notificationRepositoryProvider).deleteNotification(n.id),
      child: InkWell(
        onTap: () => _open(n),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: n.title,
                        children: [
                          if (!n.isRead)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Icon(Icons.circle, size: 8, color: c.accent, semanticLabel: 'New'),
                              ),
                            ),
                        ],
                      ),
                      style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3),
                    ),
                    if (n.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        n.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_when(n.createdAt, now), style: EwuText.caption(c.textSecondary, tabular: true)),
                  if (n.payload?.containsKey('url') ?? false) ...[
                    const SizedBox(height: 6),
                    Icon(Icons.download_rounded, size: 18, color: c.accent, semanticLabel: 'Has a file'),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
