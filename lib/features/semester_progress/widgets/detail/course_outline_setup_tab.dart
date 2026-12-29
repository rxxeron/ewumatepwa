import 'package:flutter/material.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../core/widgets/primitives/ewu_stats.dart';
import '../../controllers/course_marks_controller.dart';
import 'course_marks_input_tab.dart';

/// How the 100 marks of a course are split, and how its quizzes count.
class CourseOutlineSetupTab extends StatelessWidget {
  final CourseMarksController marksController;
  final ValueChanged<String> onStrategyChanged;

  const CourseOutlineSetupTab({super.key, required this.marksController, required this.onStrategyChanged});

  static const _strategies = {
    'best_one': ('Best one', 'Only the highest quiz counts'),
    'best_n': ('Best few, added up', 'You choose how many'),
    'average_n': ('Average of the best few', 'You choose how many'),
    'sum_all': ('All of them, added up', 'Every quiz counts in full'),
    'average_all': ('Average of all', 'Every quiz counts the same'),
  };

  Future<void> _pick(BuildContext context) async {
    final c = context.ewuColors;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(EwuSpace.xs, EwuSpace.xl, EwuSpace.xs, EwuSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, EwuSpace.xs),
                child: Text('How do quizzes count?', style: EwuText.title(c.textPrimary)),
              ),
              for (final e in _strategies.entries)
                EwuRow(
                  title: e.value.$1,
                  subtitle: e.value.$2,
                  onTap: () => Navigator.pop(sheet, e.key),
                  trailing: e.key == marksController.quizStrategy ? Icon(Icons.check_rounded, color: c.accent) : null,
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onStrategyChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final m = marksController;
    final total = m.getTotalOutline();
    final (name, detail) = _strategies[m.quizStrategy] ?? _strategies['best_one']!;
    final needsN = m.quizStrategy == 'best_n' || m.quizStrategy == 'average_n';
    final hasShort = m.parts.any((p) => p.label == 'Short quizzes' && p.max > 0);
    const main = {'Quizzes', 'Mid exam', 'Final exam', 'Assignment', 'Attendance'};

    Widget rows(Iterable<CoursePart> parts) => EwuGroup(
          children: [for (final p in parts) MarkRow(label: p.label, controller: p.outline, hint: '0')],
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xl),
      children: [
        EwuHeading(
          'Marks for each part',
          side: total > 100 ? 'Total ${MarksNeeded.number(total)}, must be 100' : 'Total ${MarksNeeded.number(total)}',
          sideColor: total > 100 ? c.error : (total == 100 ? c.success : null),
        ),
        rows(m.parts.where((p) => main.contains(p.label))),
        const EwuHeading('How quizzes count'),
        EwuGroup(
          children: [
            EwuRow(
              title: name,
              subtitle: detail,
              onTap: () => _pick(context),
              trailing: Text('Change', style: EwuText.body(c.accent, weight: FontWeight.w600)),
            ),
            if (needsN) MarkRow(label: 'Quizzes that count', controller: m.quizNCtrl, hint: '1'),
            if (needsN && hasShort) MarkRow(label: 'Short quizzes that count', controller: m.shortQuizNCtrl, hint: '1'),
          ],
        ),
        const EwuHeading('Other parts', side: 'Leave empty if not used'),
        rows(m.parts.where((p) => !main.contains(p.label))),
      ],
    );
  }
}
