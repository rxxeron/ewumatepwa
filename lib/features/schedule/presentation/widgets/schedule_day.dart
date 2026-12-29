import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/task.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/course_utils.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../dashboard/dashboard_logic.dart';
import 'class_session_tile.dart';

/// One day of the schedule: its name, then holiday, events, tasks and classes.
/// Used by both the Upcoming and the Past 7 Days tab.
class ScheduleDay extends StatelessWidget {
  final Map<String, dynamic> day;
  final List<Task> allTasks;
  final void Function(ScheduleItem item, String dateStr) onDeleteClass;
  final void Function(ScheduleItem item, String dateStr) onCancelClass;
  final bool showConflicts;

  const ScheduleDay({
    super.key,
    required this.day,
    required this.allTasks,
    required this.onDeleteClass,
    required this.onCancelClass,
    this.showConflicts = false,
  });

  /// Another class of the day at an overlapping time.
  static bool conflicts(ScheduleItem c, List<ScheduleItem> classes) {
    final start = CourseUtils.parseTimeToDouble(c.startTime);
    final end = CourseUtils.parseTimeToDouble(c.endTime);
    return classes.any((o) =>
        !identical(o, c) &&
        start < CourseUtils.parseTimeToDouble(o.endTime) &&
        CourseUtils.parseTimeToDouble(o.startTime) < end);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final raw = day['date'];
    final date = raw is DateTime ? raw : DateTime.tryParse('$raw') ?? DateTime.now();
    final dateStr = day['dateStr'] as String;
    final now = DateTime.now();
    final isToday = DateUtils.isSameDay(date, now);
    final holiday = day['isHoliday'] == true ? (day['holidayReason']?.toString() ?? '') : null;
    final classes = day['classes'] as List<ScheduleItem>? ?? const [];
    final events = [
      for (final ev in List<Map<String, dynamic>>.from(day['events'] ?? []))
        (ev['title'] ?? ev['name'] ?? '').toString(),
    ].where((t) => t.toLowerCase() != (day['holidayReason']?.toString() ?? '').toLowerCase());
    final tasks = allTasks.where((t) => !t.isCompleted && DateUtils.isSameDay(t.dueDate, date));
    final free = holiday == null && classes.isEmpty && events.isEmpty && tasks.isEmpty;

    Widget note(IconData icon, String text) => EwuSurfaceCard(
          margin: const EdgeInsets.only(bottom: EwuSpace.sm),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colors.textMuted),
              const SizedBox(width: EwuSpace.sm),
              Expanded(child: Text(text, style: EwuText.body(colors.textPrimary))),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(EwuSpace.xxs, EwuSpace.md, EwuSpace.xxs, free ? 0 : EwuSpace.sm),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  DateFormat('EEEE, d MMMM').format(date),
                  style: EwuText.headline(free ? colors.textMuted : colors.textPrimary),
                ),
              ),
              if (isToday)
                Text('Today', style: EwuText.label(colors.accent))
              else if (free)
                Text('No classes', style: EwuText.label(colors.textMuted, weight: FontWeight.w400)),
            ],
          ),
        ),
        if (free && isToday) note(Icons.done_all_rounded, 'No classes today'),
        if (holiday != null) note(Icons.celebration_outlined, holiday.isEmpty ? 'Holiday' : holiday),
        for (final title in events) note(Icons.event_note_outlined, title),
        for (final task in tasks)
          note(Icons.assignment_outlined, task.courseCode != null ? '${task.courseCode}: ${task.title}' : task.title),
        for (final c in classes) ...[
          if (showConflicts && conflicts(c, classes))
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.xxs, 0, EwuSpace.xxs, 6),
              child: Text('Same time as another class', style: EwuText.label(colors.warning)),
            ),
          ClassSessionTile(item: c, trailing: c.isCancelled ? null : _menu(context, c, dateStr)),
        ],
      ],
    );
  }

  Widget _menu(BuildContext context, ScheduleItem c, String dateStr) {
    final added = c.isManual || c.isMakeup;
    return PopupMenuButton<void>(
      tooltip: 'Options for ${ClassSessionTile.nameOf(c)}',
      icon: Icon(Icons.more_vert_rounded, color: context.ewuColors.textMuted),
      itemBuilder: (_) => [
        PopupMenuItem(
          onTap: () => added ? onDeleteClass(c, dateStr) : onCancelClass(c, dateStr),
          child: Text(added ? 'Delete this class' : 'Cancel this class'),
        ),
      ],
    );
  }
}
