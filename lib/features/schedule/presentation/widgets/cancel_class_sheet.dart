import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/course_utils.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../dashboard/dashboard_logic.dart';

enum CancelChoice { makeup, noMakeup }

/// Asks how to cancel one class; null keeps it.
Future<CancelChoice?> askCancelClass(BuildContext context, ScheduleItem item, DateTime? day) =>
    showAppSheet<CancelChoice>(context, builder: (_) => CancelClassSheet(item: item, day: day));

class CancelClassSheet extends StatelessWidget {
  final ScheduleItem item;
  final DateTime? day;
  const CancelClassSheet({super.key, required this.item, required this.day});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final now = DateTime.now(), d = day;
    final when = d == null
        ? ''
        : DateUtils.isSameDay(d, now)
            ? 'Today'
            : DateUtils.isSameDay(d, now.add(const Duration(days: 1)))
                ? 'Tomorrow'
                : DateFormat('EEEE d MMMM').format(d);
    final lab = CourseUtils.normalizeSessionType(item.sessionType) == 'Lab';
    final name = item.courseName.isEmpty ? item.courseCode : item.courseName;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.sm, EwuSpace.lg, EwuSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cancel $name${lab ? ' lab' : ''}?', style: EwuText.title(c.textPrimary)),
          const SizedBox(height: EwuSpace.xxs),
          Text(
            [
              when,
              if (item.startTime.isNotEmpty) '${item.startTime} to ${item.endTime}',
              if (item.room.isNotEmpty && item.room != 'TBA') 'room ${item.room}',
            ].where((s) => s.isNotEmpty).join(', '),
            style: EwuText.body(c.textSecondary),
          ),
          const SizedBox(height: EwuSpace.lg),
          EwuPillButton(
            label: 'Cancel and set a makeup',
            height: 52,
            onPressed: () => Navigator.pop(context, CancelChoice.makeup),
          ),
          const SizedBox(height: EwuSpace.sm),
          EwuPillButton(
            label: 'Cancel, no makeup',
            height: 52,
            variant: EwuButtonVariant.secondary,
            onPressed: () => Navigator.pop(context, CancelChoice.noMakeup),
          ),
          const SizedBox(height: EwuSpace.xs),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Keep the class')),
        ],
      ),
    );
  }
}
