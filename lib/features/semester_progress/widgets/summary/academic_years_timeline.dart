import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/academic_providers.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/utils/normalize.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../semester_summary_providers.dart';

/// One card a year with the result of each of its semesters.
class AcademicYearsTimeline extends ConsumerWidget {
  final List<AcademicYear> years;
  final List<ScholarshipAward> awards;
  const AcademicYearsTimeline({super.key, required this.years, required this.awards});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    if (years.isEmpty) {
      return Text('Your results show here after your first semester.', style: EwuText.body(c.textSecondary));
    }
    final running = normSemester(ref.watch(academicStateProvider).value?.currentSemesterCode);
    final likely = ref.watch(projectedSGPAProvider);
    return Column(
      children: [
        for (final y in years)
          EwuSurfaceCard(
            margin: const EdgeInsets.only(bottom: EwuSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Year ${y.yearNumber}', style: EwuText.body(c.textPrimary, weight: FontWeight.w600))),
                    Text('${MarksNeeded.number(y.totalCreditsEarned)} credits',
                        style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
                const SizedBox(height: EwuSpace.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in y.semesters)
                      Expanded(
                        child: () {
                          final now = s.id == 'ongoing' || (normSemester(s.semesterCode) == running && (s.tgpa ?? 0) == 0);
                          final value = now ? (likely > 0 ? likely.toStringAsFixed(2) : 'Now') : (s.tgpa ?? 0).toStringAsFixed(2);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(value,
                                  style: EwuText.headline(now ? c.accent : c.textPrimary, tabular: true).copyWith(fontSize: 18)),
                              Text(
                                semesterLabel(s.semesterCode).replaceAllMapped(RegExp(r' 20(\d{2})$'), (m) => ' ${m.group(1)}'),
                                style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                              ),
                              if (now && likely > 0)
                                Text('likely', style: EwuText.caption(c.textMuted, weight: FontWeight.w400)),
                            ],
                          );
                        }(),
                      ),
                  ],
                ),
                for (final a in awards.where((a) => a.forYear == y.yearNumber + 1)) ...[
                  const SizedBox(height: EwuSpace.sm),
                  Text('${a.tier.replaceFirst(' 100%', '')}: ${MarksNeeded.number(a.waiver)}% off in year ${a.forYear}',
                      style: EwuText.label(c.success)),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
