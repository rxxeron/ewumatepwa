import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/marks_needed.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_stats.dart';

class AttendanceSession {
  final DateTime date;
  final String type; // 'Theory' or 'Lab'
  AttendanceSession(this.date, this.type);

  String get dateKey => DateFormat('yyyy-MM-dd').format(date);
  String get key => '${dateKey}_$type';
}

/// Every class held so far, and whether the student was there.
class AttendanceSessionsTab extends StatelessWidget {
  final bool isLoading;
  final String errorMessage;
  final List<AttendanceSession> sessions;
  final Map<String, String> markedDates;
  final VoidCallback onRetry;
  final VoidCallback onAddMakeup;
  final void Function(String sessionKey, String? newStatus) onStatusChanged;

  const AttendanceSessionsTab({
    super.key,
    required this.isLoading,
    required this.errorMessage,
    required this.sessions,
    required this.markedDates,
    required this.onRetry,
    required this.onAddMakeup,
    required this.onStatusChanged,
  });

  /// Older versions saved a day without saying theory or lab. That still counts,
  /// unless the other class of the day has its own answer.
  String? _statusOf(AttendanceSession s) {
    final own = markedDates[s.key];
    if (own != null) return own;
    final other = '${s.dateKey}_${s.type == 'Lab' ? 'Theory' : 'Lab'}';
    return markedDates.containsKey(other) ? null : markedDates[s.dateKey];
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const EwuLoading();
    if (errorMessage.isNotEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 40),
          EwuEmptyState(
            icon: Icons.event_busy_rounded,
            title: 'Could not load your classes',
            subtitle: 'Check your internet and try again.',
            actionLabel: 'Try again',
            onAction: onRetry,
          ),
        ],
      );
    }

    int count(String status, [String? type]) =>
        sessions.where((s) => _statusOf(s) == status && (type == null || s.type == type)).length;
    final joined = count('joined');
    final held = joined + count('missed');
    final room = AttendanceRoom(joined, held);
    final hasLab = sessions.any((s) => s.type == 'Lab');
    String split(String type) => '${count('joined', type)} of ${count('joined', type) + count('missed', type)}';

    final makeup = EwuPillButton(
      label: 'Add a makeup class',
      height: 52,
      variant: EwuButtonVariant.secondary,
      onPressed: onAddMakeup,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.sm, EwuSpace.lg, EwuSpace.xl),
      children: [
        EwuProgressCard(
          value: '$joined',
          of: 'of $held classes',
          progress: held > 0 ? joined / held : 0,
          sentence: room.sentence,
          alert: room.low,
          note: hasLab ? 'Theory ${split('Theory')}, lab ${split('Lab')}' : null,
        ),
        const SizedBox(height: EwuSpace.sm),
        if (sessions.isEmpty)
          const EwuEmptyState(
            icon: Icons.event_available_rounded,
            title: 'No classes yet',
            subtitle: 'They appear here after each class day.',
          )
        else
          EwuGroup(children: [for (final s in sessions) _row(context, s, hasLab)]),
        const SizedBox(height: EwuSpace.sm),
        makeup,
      ],
    );
  }

  Widget _row(BuildContext context, AttendanceSession s, bool hasLab) {
    final c = context.ewuColors;
    final status = _statusOf(s);
    final day = DateFormat('EEEE, d MMMM').format(s.date);
    void mark(String? value) {
      HapticFeedback.lightImpact();
      onStatusChanged(s.key, value);
    }

    Widget word(String text, Color color) => Text(text, style: EwuText.label(color, weight: FontWeight.w500));
    return EwuRow(
      title: day,
      subtitle: hasLab ? s.type : null,
      trailing: switch (status) {
        'holiday' => word('Holiday', c.textMuted),
        'cancelled' => word('Cancelled', c.textMuted),
        'joined' || 'missed' => TextButton(
            onPressed: () => mark(null),
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(48, 48)),
            child: Semantics(
              hint: 'Tap to change',
              child: status == 'joined' ? word('Attended', c.textSecondary) : word('Missed', c.error),
            ),
          ),
        _ => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'I missed $day',
                onPressed: () => mark('missed'),
                icon: Icon(Icons.close_rounded, color: c.textSecondary),
              ),
              IconButton(
                tooltip: 'I was there on $day',
                onPressed: () => mark('joined'),
                icon: Icon(Icons.check_rounded, color: c.accent),
              ),
            ],
          ),
      },
    );
  }
}
