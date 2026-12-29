import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../core/theme/ewu_tokens.dart';

/// Clean, high-contrast task preview section for the Dashboard.
class DashboardTasksPreview extends StatelessWidget {
  final List<Map<String, dynamic>> tasks;
  final VoidCallback onSeeAll;
  final void Function(Map<String, dynamic> task) onTaskTap;

  const DashboardTasksPreview({
    super.key,
    required this.tasks,
    required this.onSeeAll,
    required this.onTaskTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final pendingTasks = tasks.where((t) {
      if ((t['is_completed'] ?? false) || (t['is_missed'] ?? false)) return false;
      return true;
    }).take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'Upcoming tasks',
              style: GoogleFonts.sora(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colors.primaryText,
                letterSpacing: -0.3,
              ),
            ),
            TextButton(
              onPressed: onSeeAll,
              child: Text(
                'See all',
                style: GoogleFonts.inter(
                  color: colors.primaryCyan,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (pendingTasks.isEmpty)
          EwuSurfaceCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(EwuSpace.md),
              child: Text('Nothing due yet', style: EwuText.body(colors.textSecondary)),
            ),
          )
        else ...[
          ...pendingTasks.map((t) {
            final dueDateStr = t['due_date']?.toString();
            final dueDate = dueDateStr != null ? DateTime.tryParse(dueDateStr) : null;
            final formattedDue = dueDate != null
                ? DateFormat('MMM d, h:mm a').format(dueDate.toLocal())
                : 'No due date';

            return EwuSurfaceCard(
              margin: const EdgeInsets.only(bottom: EwuSpace.sm),
              onTap: () => onTaskTap(t),
              child: Row(
                children: [
                  Icon(Icons.check_box_outline_blank_rounded, color: colors.textMuted),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t['title']?.toString() ?? 'Untitled task',
                          style: EwuText.body(colors.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${t['course_code']?.toString() ?? 'General'}, $formattedDue",
                          style: EwuText.label(colors.textSecondary, weight: FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.textMuted),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
