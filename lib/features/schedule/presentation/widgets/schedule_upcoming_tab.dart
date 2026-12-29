import 'package:flutter/material.dart';
import '../../../../core/models/task.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../dashboard/dashboard_logic.dart';
import 'schedule_day.dart';

class ScheduleUpcomingTab extends StatelessWidget {
  final String semCode;
  final List<Task> allTasks;
  final List<Map<String, dynamic>> twoWeekSchedule;
  final DateTime? selectedScheduleDate;
  final ValueChanged<DateTime>? onDateSelected;
  final VoidCallback onSyncRoutine;
  final void Function(ScheduleItem item, String dateStr) onDeleteClass;
  final void Function(ScheduleItem item, String dateStr) onCancelClass;

  const ScheduleUpcomingTab({
    super.key,
    required this.semCode,
    required this.allTasks,
    required this.twoWeekSchedule,
    this.selectedScheduleDate,
    this.onDateSelected,
    required this.onSyncRoutine,
    required this.onDeleteClass,
    required this.onCancelClass,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final upcomingDays = twoWeekSchedule.where((day) {
      final date = day['date'] as DateTime;
      return !date.isBefore(today);
    }).toList();

    if (upcomingDays.isEmpty) {
      return Center(
        child: EwuEmptyState(
          icon: Icons.calendar_today_rounded,
          title: 'No upcoming classes',
          subtitle: 'Nothing is planned for this semester yet.',
          ctaLabel: 'Sync my timetable',
          onCtaPressed: onSyncRoutine,
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: upcomingDays.length,
      itemBuilder: (_, i) => ScheduleDay(
        day: upcomingDays[i],
        allTasks: allTasks,
        onDeleteClass: onDeleteClass,
        onCancelClass: onCancelClass,
        showConflicts: true,
      ),
    );
  }
}
