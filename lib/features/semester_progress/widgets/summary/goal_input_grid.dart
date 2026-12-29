import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/semester_course_marks.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/grade_helper.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/utils/normalize.dart';
import '../../../../core/widgets/ewu_campus.dart';
import '../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../semester_summary_providers.dart';

/// A goal for each course of this semester, and the marks it still takes.
class GoalInputGrid extends ConsumerWidget {
  final AsyncValue<List<SemesterCourseMarks>> currentMarksAsync;
  const GoalInputGrid({super.key, required this.currentMarksAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    if (currentMarksAsync.hasError) {
      return const EwuEmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load your courses', subtitle: 'Pull down to try again.');
    }
    final marks = currentMarksAsync.value;
    if (marks == null) return const EwuLoading();
    if (marks.isEmpty) {
      return const EwuEmptyState(
        icon: Icons.school_outlined,
        title: 'No courses this semester',
        subtitle: 'Add your courses first, then pick a goal for each one.',
      );
    }
    final goals = ref.watch(goalGradesProvider);
    final cgpa = ref.watch(projectedCGPAProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pick a goal for each course', style: EwuText.title(c.textPrimary)),
        const SizedBox(height: EwuSpace.xxs),
        Text('We show the marks you still need.', style: EwuText.body(c.textSecondary)),
        const SizedBox(height: EwuSpace.md),
        for (final m in marks) _CourseGoal(course: m, goals: goals),
        if (cgpa != null && cgpa > 0)
          EwuSurfaceCard(
            child: Row(
              children: [
                Expanded(child: Text('CGPA if you reach them', style: EwuText.body(c.textSecondary))),
                Text(cgpa.toStringAsFixed(2), style: EwuText.title(c.textPrimary, tabular: true)),
              ],
            ),
          ),
      ],
    );
  }
}

class _CourseGoal extends ConsumerWidget {
  final SemesterCourseMarks course;
  final Map<String, String> goals;
  const _CourseGoal({required this.course, required this.goals});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    final policy = GradeHelper.getPolicyForSemester(course.semesterCode);
    final grades = GradeHelper.gradesFor(policy).where((g) => g != 'F').toList();
    final saved = goals[normCourse(course.courseCode)] ?? goals[course.courseCode] ?? course.gradeGoal ?? 'A';
    final goal = grades.contains(saved) ? saved : 'A';
    final needed = MarksNeeded(
        grade: goal, policy: policy, obtained: course.totalObtained, evaluated: course.totalEvaluated);
    final name = (course.courseName ?? '').isEmpty ? course.courseCode : course.courseName!;
    return EwuSurfaceCard(
      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
      child: Row(
        children: [
          EwuCourseCode(course.courseCode),
          const SizedBox(width: EwuSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                const SizedBox(height: 2),
                Text(needed.short,
                    style: EwuText.label(needed.possible ? c.textSecondary : c.error, weight: FontWeight.w400)),
              ],
            ),
          ),
          const SizedBox(width: EwuSpace.xs),
          PopupMenuButton<String>(
            tooltip: 'Goal for ${course.courseCode}',
            initialValue: goal,
            onSelected: (g) => ref.read(goalGradesProvider.notifier).updateGoal(course.courseCode, g),
            itemBuilder: (_) => [for (final g in grades) PopupMenuItem(value: g, child: Text(g))],
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
              decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(EwuRadius.control)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(goal, style: EwuText.body(c.accent, weight: FontWeight.w700)),
                  Icon(Icons.expand_more_rounded, size: 20, color: c.accent),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
