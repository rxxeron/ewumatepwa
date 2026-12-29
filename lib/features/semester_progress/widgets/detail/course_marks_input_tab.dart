import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../core/widgets/primitives/ewu_stats.dart';
import '../../controllers/course_marks_controller.dart';

/// The marks of one course: what is in so far, and what is still needed.
class CourseMarksInputTab extends StatelessWidget {
  final CourseMarksController marksController;
  final VoidCallback onMarksChanged;
  final VoidCallback onOpenSetup;

  const CourseMarksInputTab({
    super.key,
    required this.marksController,
    required this.onMarksChanged,
    required this.onOpenSetup,
  });

  @override
  Widget build(BuildContext context) {
    final m = marksController;
    if (m.getTotalOutline() <= 0) {
      return ListView(
        children: [
          const SizedBox(height: 40),
          EwuEmptyState(
            icon: Icons.tune_rounded,
            title: 'Set up this course first',
            subtitle: 'Say how the 100 marks are split, for example 25 for the mid exam.',
            actionLabel: 'Open Setup',
            onAction: onOpenSetup,
          ),
        ],
      );
    }

    final needed = m.marksNeeded;
    final failedFinal = m.finalTooLow;
    final parts = m.parts.where((p) => p.max > 0 && !p.isQuiz).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.sm, EwuSpace.lg, EwuSpace.xl),
      children: [
        EwuProgressCard(
          value: MarksNeeded.number(needed.obtained),
          of: 'of ${MarksNeeded.number(needed.evaluated)} marks so far',
          progress: needed.evaluated > 0 ? needed.obtained / needed.evaluated : 0,
          sentence: failedFinal ? 'The final exam is below 30%, which makes the course an F.' : needed.sentence,
          alert: failedFinal || (needed.evaluated > 0 && needed.obtained / needed.evaluated < 0.6),
        ),
        for (final p in m.parts)
          if (p.isQuiz && p.max > 0) ..._quizzes(context, p),
        if (parts.isNotEmpty) ...[
          const EwuHeading('Exams and other parts'),
          EwuGroup(
            children: [
              for (final p in parts)
                MarkRow(
                  label: p.label,
                  controller: p.obtained,
                  of: 'of ${MarksNeeded.number(p.max)}',
                  hint: 'Add',
                  tooMuch: p.tooMuch,
                ),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _quizzes(BuildContext context, CoursePart p) {
    final c = context.ewuColors;
    final list = p.quizzes!;
    final name = p.label == 'Quizzes' ? 'Quiz' : 'Short quiz';
    return [
      EwuHeading(
        p.label,
        side: list.isEmpty
            ? 'Out of ${MarksNeeded.number(p.max)}'
            : 'Counts as ${MarksNeeded.number(marksController.calculateQuizzes(list))} of ${MarksNeeded.number(p.max)}',
      ),
      EwuGroup(
        children: [
          for (final (i, ctrl) in list.indexed)
            MarkRow(
              key: ObjectKey(ctrl),
              label: '$name ${i + 1}',
              controller: ctrl,
              hint: 'Mark',
              onChanged: (_) => onMarksChanged(),
              onRemove: () {
                list.removeAt(i);
                onMarksChanged();
              },
            ),
          InkWell(
            onTap: () {
              list.add(TextEditingController());
              onMarksChanged();
            },
            child: SizedBox(
              height: 52,
              width: double.infinity,
              child: Center(
                child: Text('Add a ${name.toLowerCase()}', style: EwuText.body(c.accent, weight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
    ];
  }
}

/// A name and a number that can be typed over.
class MarkRow extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? of;
  final String hint;
  final bool tooMuch;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onRemove;
  const MarkRow({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    this.of,
    this.tooMuch = false,
    this.onChanged,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16),
      child: Row(
        children: [
          Expanded(
            child: ExcludeSemantics(child: Text(label, style: EwuText.body(c.textPrimary))),
          ),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(68).clamp(68, 110),
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textAlign: TextAlign.end,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                style: EwuText.headline(tooMuch ? c.error : c.textPrimary, tabular: true),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: EwuText.body(c.accent, weight: FontWeight.w600),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.accent, width: 2)),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          if (of != null)
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(50).clamp(50, 80),
              child: Text(of!,
                  textAlign: TextAlign.end, style: EwuText.label(tooMuch ? c.error : c.textSecondary, weight: FontWeight.w400)),
            ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove $label',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: Icon(Icons.close_rounded, size: 20, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}
