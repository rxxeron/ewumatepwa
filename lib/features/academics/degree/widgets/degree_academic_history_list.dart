import 'package:flutter/material.dart';

import '../../../../core/models/semester_summary.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/utils/normalize.dart';
import '../../../../core/widgets/primitives/ewu_course_code.dart';

/// Every finished semester, newest first; a tap shows its courses and grades.
class DegreeAcademicHistoryList extends StatelessWidget {
  final List<SemesterSummary> summaries;
  final Map<String, String> courseNames;
  const DegreeAcademicHistoryList({super.key, required this.summaries, this.courseNames = const {}});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Column(
      children: [
        for (final s in summaries)
          Padding(
            padding: const EdgeInsets.only(bottom: EwuSpace.sm),
            child: Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(EwuRadius.card),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                iconColor: c.textSecondary,
                collapsedIconColor: c.textMuted,
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                title: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(semesterLabel(s.semesterCode), style: EwuText.body(c.textPrimary, weight: FontWeight.w600)),
                          Text('${s.courses.length} courses, ${MarksNeeded.number(s.creditsEarned ?? 0)} credits',
                              style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                        ],
                      ),
                    ),
                    Text((s.tgpa ?? 0).toStringAsFixed(2), style: EwuText.headline(c.textPrimary, tabular: true)),
                  ],
                ),
                children: [
                  for (final course in s.courses)
                    if (course is Map)
                      () {
                        final code = '${course['course_code'] ?? course['code'] ?? course['courseCode'] ?? ''}';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              EwuCourseCode(code),
                              const SizedBox(width: EwuSpace.sm),
                              Expanded(
                                child: Text(courseNames[normCourse(code)] ?? '',
                                    style: EwuText.label(c.textPrimary, weight: FontWeight.w400)),
                              ),
                              Text('${course['grade'] ?? course['Grade'] ?? ''}',
                                  style: EwuText.body(c.textPrimary, weight: FontWeight.w600)),
                            ],
                          ),
                        );
                      }(),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('CGPA after this semester', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                        ),
                        Text((s.cgpa ?? 0).toStringAsFixed(2), style: EwuText.label(c.textPrimary, tabular: true)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
