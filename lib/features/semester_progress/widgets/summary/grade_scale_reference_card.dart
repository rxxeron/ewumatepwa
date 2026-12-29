import 'package:flutter/material.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/grade_helper.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../core/widgets/primitives/ewu_stats.dart';

/// Marks and grade points of each of EWU's three grading scales.
class GradeScaleReferenceCard extends StatefulWidget {
  /// The scale of the student's current semester, shown first.
  final String semesterCode;
  const GradeScaleReferenceCard({super.key, required this.semesterCode});

  @override
  State<GradeScaleReferenceCard> createState() => _GradeScaleReferenceCardState();
}

class _GradeScaleReferenceCardState extends State<GradeScaleReferenceCard> {
  late String _policy = GradeHelper.getPolicyForSemester(widget.semesterCode);

  static const _names = {
    'revised': 'From Spring 2027',
    'modern': 'Fall 2023 to Fall 2026',
    'legacy': 'Before Fall 2023',
  };

  @override
  void didUpdateWidget(GradeScaleReferenceCard old) {
    super.didUpdateWidget(old);
    if (old.semesterCode != widget.semesterCode) _policy = GradeHelper.getPolicyForSemester(widget.semesterCode);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final cutoffs = GradeHelper.markCutoffs[_policy]!;
    final points = _policy == 'modern' ? GradeHelper.defaultModernScale : GradeHelper.defaultLegacyScale;

    Widget row(String grade, String marks, double point) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(52),
                child: Text(grade, style: EwuText.headline(c.textPrimary)),
              ),
              Expanded(child: Text(marks, style: EwuText.body(c.textSecondary))),
              Text(point.toStringAsFixed(2), style: EwuText.headline(c.textPrimary, tabular: true).copyWith(fontSize: 15)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EwuHeading('Grade scale'),
        Wrap(
          spacing: EwuSpace.xs,
          runSpacing: EwuSpace.xs,
          children: [
            for (final e in _names.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: _policy == e.key,
                showCheckmark: false,
                onSelected: (_) => setState(() => _policy = e.key),
              ),
          ],
        ),
        const SizedBox(height: EwuSpace.sm),
        EwuGroup(
          children: [
            for (final (i, (grade, min)) in cutoffs.indexed)
              row(
                grade,
                i == 0
                    ? '${MarksNeeded.number(min)} and above'
                    : '${MarksNeeded.number(min)} to ${MarksNeeded.number(cutoffs[i - 1].$2 - 1)}',
                points[grade] ?? 0,
              ),
            row('F', 'Below ${MarksNeeded.number(cutoffs.last.$2)}', 0),
          ],
        ),
        if (_policy == 'revised')
          Padding(
            padding: const EdgeInsets.fromLTRB(4, EwuSpace.sm, 4, 0),
            child: Text('You also need at least 30% in the final exam to pass.',
                style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
          ),
      ],
    );
  }
}
