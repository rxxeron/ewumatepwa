import 'package:flutter/material.dart';
import '../../../core/models/semester_course_marks.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';

class CourseProgressCard extends StatelessWidget {
  final Map<String, dynamic> courseData;
  final String? courseName;
  final VoidCallback onTap;

  const CourseProgressCard({
    super.key,
    required this.courseData,
    this.courseName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final code = (courseData['course_code'] ?? 'Course').toString().toUpperCase();
    final name = courseName ?? 'Course Full Name';

    final safeData = Map<String, dynamic>.from(courseData);
    safeData['id'] ??= 'fallback_id_$code';
    safeData['user_id'] ??= 'fallback_user';
    safeData['semester_code'] ??= 'unknown_sem';
    safeData['course_code'] ??= code;

    final courseModel = SemesterCourseMarks.fromJson(safeData);
    final percent = courseModel.percentSoFar;

    // Attendance calculation
    final extra = courseData['marks_data'] ?? {};
    final attendance = extra['attendance'] ?? {};
    final dates = attendance['dates'] as Map<dynamic, dynamic>? ?? {};
    final types = attendance['types'] as Map<dynamic, dynamic>? ?? {};

    final Set<String> keysToIgnore = {};
    dates.forEach((keyStr, _) {
      final key = keyStr.toString();
      if (key.contains('_')) {
        keysToIgnore.add(key.split('_')[0]);
      }
    });

    int joinedTheory = 0;
    int conductedTheory = 0;
    int joinedLab = 0;
    int conductedLab = 0;

    dates.forEach((keyStr, status) {
      final key = keyStr.toString();
      if (keysToIgnore.contains(key)) return;
      final type = types[key]?.toString() ?? (key.endsWith('_Lab') ? 'Lab' : 'Theory');

      if (status == 'joined') {
        if (type == 'Lab') {
          joinedLab++;
          conductedLab++;
        } else {
          joinedTheory++;
          conductedTheory++;
        }
      } else if (status == 'missed') {
        if (type == 'Lab') {
          conductedLab++;
        } else {
          conductedTheory++;
        }
      }
    });

    final classes = conductedTheory + conductedLab;
    final joined = joinedTheory + joinedLab;

    return EwuSurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(code, style: EwuText.headline(colors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: EwuText.label(colors.textSecondary, weight: FontWeight.w400),
          ),
          const Spacer(),
          if (percent != null) ...[
            Text('${percent.round()}%', style: EwuText.display(colors.textPrimary, tabular: true)),
            const SizedBox(height: EwuSpace.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: percent / 100,
                backgroundColor: colors.surfaceRaised,
                color: courseModel.needsWork ? colors.error : colors.accent,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: EwuSpace.xs),
            Text(
              '${_formatMark(courseModel.totalObtained)} of ${_formatMark(courseModel.totalEvaluated)} marks',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EwuText.label(colors.textSecondary, weight: FontWeight.w400, tabular: true),
            ),
          ] else
            Text('Add marks', style: EwuText.label(colors.accent)),
          const SizedBox(height: 2),
          Text(
            classes == 0 ? 'No classes marked yet' : 'In class $joined of $classes',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EwuText.label(
              classes > 0 && joined / classes < 0.75 ? colors.error : colors.textSecondary,
              weight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatMark(dynamic val) {
    if (val == null) return '';
    final d = double.tryParse(val.toString().trim());
    if (d == null) return val.toString().trim();
    if (d == d.roundToDouble()) return d.toInt().toString();
    return d.toStringAsFixed(1);
  }
}
