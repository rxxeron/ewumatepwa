import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';
import 'review_draft.dart';

/// The rating part of the review form: delivery, grade, the five sliders,
/// course dynamics, quiz policy, would-take-again and traits. It edits [draft]
/// in place and calls [onChanged] so the sheet (and preview) rebuild.
class ReviewRatingSection extends StatelessWidget {
  final ReviewDraft draft;
  final VoidCallback onChanged;

  const ReviewRatingSection({super.key, required this.draft, required this.onChanged});

  void _set(VoidCallback change) {
    change();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final quizStyles = [
      (ReviewDraft.bestNMinusOneLabel(draft.quizCount), 'best_n_minus_1'),
      ('Best 1 (Highest Score)', 'best_1'),
      ('Average of All', 'average_all'),
      ('Sum of All (Cumulative)', 'sum_all'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReviewChoiceGroup(
          label: 'Course Delivery Type',
          options: const [('Theory', 'theory'), ('Lab', 'lab'), ('Both (Integrated)', 'both')],
          selected: draft.deliveryType,
          onSelected: (v) => _set(() => draft.deliveryType = v),
        ),
        _FieldLabel('Grade received (anonymous, optional)'),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String>(
            initialValue: draft.gradeReceived,
            dropdownColor: colors.surfaceRaised,
            style: GoogleFonts.inter(color: colors.textPrimary, fontSize: 13),
            hint: Text('Select grade or leave empty', style: GoogleFonts.inter(color: colors.textMuted, fontSize: 12)),
            decoration: InputDecoration(
              filled: true,
              fillColor: colors.textPrimary.withValues(alpha: 0.04),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.textPrimary.withValues(alpha: 0.1)),
              ),
            ),
            items: [for (final g in ReviewDraft.grades) DropdownMenuItem(value: g, child: Text(g))],
            onChanged: (v) => _set(() => draft.gradeReceived = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            'ACADEMIC RATINGS (1.0 TO 5.0)',
            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w800, color: colors.accent, letterSpacing: 1.0),
          ),
        ),
        ReviewSliderField(
          title: 'Teaching Clarity',
          subtitle: 'How effectively does the faculty explain concepts?',
          value: draft.clarity,
          onChanged: (v) => _set(() => draft.clarity = v),
        ),
        ReviewSliderField(
          title: 'Grading Fairness & Transparency',
          subtitle: 'Is grading objective and aligned with rubrics?',
          value: draft.gradingFairness,
          onChanged: (v) => _set(() => draft.gradingFairness = v),
        ),
        ReviewSliderField(
          title: 'Exam Alignment with Lectures',
          subtitle: 'Did midterm and final exams reflect taught material?',
          value: draft.examAlignment,
          onChanged: (v) => _set(() => draft.examAlignment = v),
        ),
        ReviewSliderField(
          title: 'Office Hours Accessibility',
          subtitle: 'How welcoming and available are they for doubts?',
          value: draft.officeHours,
          onChanged: (v) => _set(() => draft.officeHours = v),
        ),
        ReviewSliderField(
          title: 'Attendance Strictness',
          subtitle: '1 = Relaxed, 5 = Very strict on timings & presence',
          value: draft.attendanceStrictness,
          onChanged: (v) => _set(() => draft.attendanceStrictness = v),
        ),
        const SizedBox(height: 10),
        ReviewChoiceGroup(
          label: 'Workload Level',
          options: const [
            ('Light', 'light'),
            ('Manageable', 'manageable'),
            ('Heavy', 'heavy'),
            ('Overwhelming', 'overwhelming'),
          ],
          selected: draft.workload,
          onSelected: (v) => _set(() => draft.workload = v),
        ),
        ReviewChoiceGroup(
          label: 'Teaching Style / Slide Reliance',
          options: const [
            ('Pure Slides', 'pure_slides'),
            ('Slides + Whiteboard', 'slides_with_whiteboard'),
            ('Board & Discussion', 'whiteboard_discussion_heavy'),
            ('Hands-on Coding', 'hands_on_coding'),
          ],
          selected: draft.slideReliance,
          onSelected: (v) => _set(() => draft.slideReliance = v),
        ),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.quiz_rounded, color: colors.accent, size: 16),
                const SizedBox(width: 8),
                Text(
                  'QUIZ ASSESSMENT POLICY',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w800, color: colors.accent, letterSpacing: 0.8),
                ),
              ]),
              const SizedBox(height: 12),
              ReviewChoiceGroup(
                label: 'Number of quizzes (N)',
                options: const [('0 (None)', '0'), ('1', '1'), ('2', '2'), ('3', '3'), ('4', '4'), ('5', '5'), ('6+', '6+')],
                selected: draft.quizCount,
                onSelected: (v) => _set(() => draft
                  ..quizCount = v
                  ..syncQuizFrequency()),
              ),
              if (draft.quizCount != '0' && draft.quizCount != '1')
                ReviewChoiceGroup(
                  label: 'Grading style / criteria',
                  options: quizStyles,
                  selected: draft.quizGradingStyle,
                  onSelected: (v) => _set(() => draft
                    ..quizGradingStyle = v
                    ..syncQuizFrequency()),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.info_outline_rounded, color: colors.accent, size: 13),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Selected: ${draft.quizFrequency}',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: colors.accent),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
        ReviewChoiceGroup(
          label: 'Textbook Requirement',
          options: const [('Mandatory', 'mandatory'), ('Supplementary', 'supplementary'), ('Not Required', 'not_required')],
          selected: draft.textbookNeed,
          onSelected: (v) => _set(() => draft.textbookNeed = v),
        ),
        _Panel(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'Would you take this faculty again?',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    draft.wouldTakeAgain ? 'Yes, recommended' : 'No, would avoid',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: draft.wouldTakeAgain ? colors.success : colors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ]),
              ),
              Switch.adaptive(
                value: draft.wouldTakeAgain,
                activeTrackColor: colors.accent,
                onChanged: (v) => _set(() => draft.wouldTakeAgain = v),
              ),
            ],
          ),
        ),
        _FieldLabel('Tags & traits (select applicable)'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in ReviewDraft.traits)
              FilterChip(
                selected: draft.selectedTraits.contains(t),
                label: Text(
                  '#$t',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: draft.selectedTraits.contains(t) ? FontWeight.bold : FontWeight.normal,
                    color: draft.selectedTraits.contains(t) ? colors.accent : colors.textSecondary,
                  ),
                ),
                backgroundColor: colors.textPrimary.withValues(alpha: 0.04),
                selectedColor: colors.accent.withValues(alpha: 0.18),
                checkmarkColor: colors.accent,
                side: BorderSide(
                  color: draft.selectedTraits.contains(t) ? colors.accent : colors.textPrimary.withValues(alpha: 0.1),
                ),
                onSelected: (on) => _set(() => on ? draft.selectedTraits.add(t) : draft.selectedTraits.remove(t)),
              ),
          ],
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: context.ewuColors.textSecondary,
        ),
      );
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.ewuColors.textPrimary.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      );
}

/// A labelled 1.0–5.0 slider in half steps.
class ReviewSliderField extends StatelessWidget {
  final String title;
  final String subtitle;
  final double value;
  final ValueChanged<double> onChanged;

  const ReviewSliderField({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.textPrimary.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: colors.textPrimary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  value.toStringAsFixed(1),
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: colors.textMuted)),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: colors.accent,
              inactiveTrackColor: colors.borderSubtle,
              thumbColor: colors.accent,
              overlayColor: colors.accent.withValues(alpha: 0.2),
              trackHeight: 3,
            ),
            child: Slider(value: value, min: 1.0, max: 5.0, divisions: 8, onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}

/// A row of single-choice chips. Options are (label, value) pairs.
class ReviewChoiceGroup extends StatelessWidget {
  final String label;
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onSelected;

  const ReviewChoiceGroup({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel(label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (text, value) in options)
                InkWell(
                  onTap: () => onSelected(value),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: value == selected ? colors.accent.withValues(alpha: 0.2) : colors.textPrimary.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: value == selected ? colors.accent : colors.textPrimary.withValues(alpha: 0.08),
                        width: value == selected ? 1.5 : 1,
                      ),
                    ),
                    child: Text(
                      text,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: value == selected ? FontWeight.w700 : FontWeight.w500,
                        color: value == selected ? colors.accent : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
