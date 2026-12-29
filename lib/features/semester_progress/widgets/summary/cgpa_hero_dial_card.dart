import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/academics/academic_stats_providers.dart';
import '../../../../core/models/models/scholarship_rule_model.dart';
import '../../../../core/models/profile.dart';
import '../../../../core/models/semester_analytics.dart';
import '../../../../core/providers/academic_providers.dart';
import '../../../../core/repositories/progress_repository.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/utils/normalize.dart';
import '../../../../core/widgets/primitives/ewu_stats.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../semester_summary_providers.dart';

/// The scholarship levels, lowest first, with the CGPA and waiver of each.
List<({String name, double min, double waiver})> scholarshipTiers(ScholarshipRule? p) => [
      (name: 'Medha Lalon', min: p?.tierMedhaLalonMin ?? 3.50, waiver: p?.waiverMedhaLalon ?? 25),
      (name: "Dean's List", min: p?.tierDeansListMin ?? 3.75, waiver: p?.waiverDeansList ?? 50),
      (name: 'Merit 100%', min: p?.tierMerit100Min ?? 3.90, waiver: p?.waiverMerit100 ?? 100),
    ];

/// The level a CGPA reaches, or "Good" below all of them.
String standingFor(double cgpa, [ScholarshipRule? policy]) =>
    scholarshipTiers(policy).where((t) => cgpa >= t.min).lastOrNull?.name.replaceFirst(' 100%', '') ?? 'Good';

/// CGPA in large, how it moved, and the numbers behind it.
class CgpaHeroDialCard extends ConsumerWidget {
  final Profile? profile;
  final ScholarshipRule? policy;
  final SemesterAnalytics? analytics;
  const CgpaHeroDialCard({super.key, required this.profile, required this.policy, required this.analytics});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    final state = ref.watch(academicStateProvider).value;
    final past = (ref.watch(allSemesterSummariesProvider).value ?? [])
        .where((s) =>
            normSemester(s.semesterCode) != normSemester(state?.currentSemesterCode) &&
            normSemester(s.semesterCode) != normSemester(state?.nextSemesterCode))
        .toList()
      ..sort((a, b) => (semesterOrder(a.semesterCode) ?? 0).compareTo(semesterOrder(b.semesterCode) ?? 0));
    final totals = ref.watch(academicTotalsProvider).value;
    final before = past.isNotEmpty ? (past.last.cgpa ?? 0) : (totals?.cgpa ?? profile?.cgpa ?? 0);
    final hasCourses = (ref.watch(currentSemesterMarksProvider).value ?? const []).isNotEmpty;
    final cgpa = ref.watch(projectedCGPAProvider).value ?? totals?.cgpa ?? profile?.cgpa ?? 0;
    final likely = ref.watch(projectedSGPAProvider);

    final tier = scholarshipTiers(policy)
            .where((t) => t.name == ref.watch(scholarshipTargetProvider))
            .firstOrNull ??
        scholarshipTiers(policy).first;
    final change = double.parse((cgpa - before).toStringAsFixed(2));
    final short = double.parse((tier.min - cgpa).toStringAsFixed(2));

    return Column(
      children: [
        EwuSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: EwuSpace.lg),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                if (hasCourses)
                  Text('If you reach your goals', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                Text.rich(
                  TextSpan(
                    text: cgpa.toStringAsFixed(2),
                    style: EwuText.display(c.textPrimary, tabular: true).copyWith(fontSize: 42),
                    children: [TextSpan(text: '  / 4.00', style: EwuText.body(c.textSecondary).copyWith(fontSize: 16))],
                  ),
                ),
                const SizedBox(height: EwuSpace.xxs),
                Text(
                  change == 0
                      ? 'Same as last semester'
                      : '${change > 0 ? 'Up' : 'Down'} ${change.abs().toStringAsFixed(2)} from last semester',
                  style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                ),
                const SizedBox(height: 2),
                Text(
                  short <= 0
                      ? 'You are at your ${tier.min.toStringAsFixed(2)} target'
                      : '${short.toStringAsFixed(2)} below your ${tier.min.toStringAsFixed(2)} target',
                  style: EwuText.label(short <= 0 ? c.success : c.textSecondary, weight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: EwuSpace.sm),
        EwuStatGrid([
          (likely > 0 ? likely.toStringAsFixed(2) : 'None yet', 'likely this semester'),
          (MarksNeeded.number(ref.watch(currentEnrolledCreditsProvider)), 'credits now'),
          (MarksNeeded.number(analytics?.completedCredit ?? totals?.creditsEarned ?? profile?.totalCreditsEarned ?? 0), 'credits done'),
          (standingFor(cgpa, policy), 'standing'),
        ]),
      ],
    );
  }
}
