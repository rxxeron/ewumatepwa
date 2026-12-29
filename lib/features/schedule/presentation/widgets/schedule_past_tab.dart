import 'package:flutter/material.dart';
import '../../../../core/models/task.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../dashboard/dashboard_logic.dart';
import 'schedule_day.dart';

class SchedulePastTab extends StatelessWidget {
  final List<Map<String, dynamic>> twoWeekSchedule;
  final List<Task> allTasks;
  final void Function(ScheduleItem item, String dateStr) onDeleteClass;
  final void Function(ScheduleItem item, String dateStr) onCancelClass;

  const SchedulePastTab({
    super.key,
    required this.twoWeekSchedule,
    required this.allTasks,
    required this.onDeleteClass,
    required this.onCancelClass,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pastDays = twoWeekSchedule.where((day) {
      final date = day['date'] as DateTime;
      return date.isBefore(today);
    }).toList()..sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));

    if (pastDays.isEmpty) {
      return const Center(
        child: EwuEmptyState(
          icon: Icons.history_toggle_off_rounded,
          title: 'Nothing here yet',
          subtitle: 'Classes from the last 7 days show here.',
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: pastDays.length,
      itemBuilder: (_, i) => ScheduleDay(
        day: pastDays[i],
        allTasks: allTasks,
        onDeleteClass: onDeleteClass,
        onCancelClass: onCancelClass,
      ),
    );
  }
}
