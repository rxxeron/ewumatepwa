import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/utils/date_utils.dart' as date_util;
import '../../../core/utils/time_utils.dart';
import '../dashboard_logic.dart';
import 'day_off_card.dart';
import '../../schedule/presentation/widgets/class_session_tile.dart';

class DashboardScheduleTimeline extends StatelessWidget {
  final Map<String, dynamic> data;
  final VoidCallback onScheduleManagerTap;
  final void Function(ScheduleItem item) onMarkAttendance;

  const DashboardScheduleTimeline({
    super.key,
    required this.data,
    required this.onScheduleManagerTap,
    required this.onMarkAttendance,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final status = data['status'];
    final reason = data['reason'] ?? "";
    final schedule = (data['schedule'] as List?)?.cast<ScheduleItem>() ?? [];
    final targetDateRaw = data['targetDate'] ?? data['date'];
    final DateTime? targetDate = targetDateRaw is String
        ? DateTime.tryParse(targetDateRaw)
        : targetDateRaw as DateTime?;

    final isToday = targetDate != null && date_util.DateUtils.isToday(targetDate);
    final isTomorrow = targetDate != null && date_util.DateUtils.isTomorrow(targetDate);

    String title = targetDate != null ? DateFormat('EEEE').format(targetDate) : "Schedule";
    if (isToday) title = "Today's Schedule";
    if (isTomorrow) title = "Tomorrow's Schedule";

    final displayDate = targetDate != null ? DateFormat('EEEE, MMM d').format(targetDate) : "";

    // The highlighted next-class tile is only shown for an upcoming or ongoing active class (never cancelled)
    final upcomingActiveClasses = schedule.where((item) {
      if (item.isCancelled) return false;
      if (isToday) {
        final now = DateTime.now();
        final currentMins = now.hour * 60 + now.minute;
        final endMins = TimeUtils.parseTime(item.endTime);
        return currentMins < endMins;
      }
      return true;
    }).toList();

    final ScheduleItem? candidate = data['next_class'] as ScheduleItem? ?? upcomingActiveClasses.firstOrNull;
    final nextClassItem = (candidate != null && !candidate.isCancelled) ? candidate : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nextClassItem != null && status != 'holiday') ...[
          ClassSessionTile.highlight(
            item: nextClassItem,
            isToday: isToday,
            targetDate: targetDate,
            onMarkAttendance: () => onMarkAttendance(nextClassItem),
            onOpenDetails: onScheduleManagerTap,
          ),
          const SizedBox(height: 16),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                title,
                style: GoogleFonts.sora(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colors.primaryText,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                displayDate,
                textAlign: TextAlign.end,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.secondaryText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (status == 'holiday') ...[
          DayOffCard(
            holiday: true,
            title: reason.isNotEmpty ? reason : 'University holiday',
            text: 'The campus is closed, so there are no classes. Time to relax!',
          ),
          if (schedule.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              "Scheduled Makeup Classes",
              style: GoogleFonts.sora(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colors.primaryCyan,
              ),
            ),
            const SizedBox(height: 8),
            ...schedule.map((item) => ClassSessionTile(item: item)),
          ],
        ]
        else if (status == 'chill')
          DayOffCard(title: 'No classes', text: reason.isNotEmpty ? reason : 'Have a coffee and enjoy your free day.')
        else if (schedule.isEmpty)
          DayOffCard(
            title: isToday ? 'No more classes today' : 'No classes',
            text: isToday ? 'You are done for the day. Time to relax.' : 'Have a coffee and enjoy your free day.',
          )
        else
          ...schedule.map((item) => ClassSessionTile(item: item)),
      ],
    );
  }
}
