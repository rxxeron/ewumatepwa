import 'package:flutter/material.dart';
import '../../core/widgets/animations/skeleton_loader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:ewumate/core/academics/academic_stats_providers.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/theme/ewu_tokens.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'package:ewumate/core/widgets/primitives/ewu_stats.dart';
import 'package:ewumate/core/widgets/primitives/ewu_tabs.dart';
import 'package:ewumate/core/repositories/progress_repository.dart';
import 'package:ewumate/core/repositories/dashboard_repository.dart';
import 'package:ewumate/core/utils/error_utils.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/glass_kit.dart';
import 'semester_summary_providers.dart';
import 'widgets/grade_distribution_chart.dart';
import 'widgets/summary/cgpa_hero_dial_card.dart';
import 'widgets/summary/scholarship_selector_card.dart';
import 'widgets/summary/goal_input_grid.dart';
import 'widgets/summary/grade_scale_reference_card.dart';
import 'widgets/summary/awards_status_card.dart';
import 'widgets/summary/academic_years_timeline.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../core/widgets/ewu_campus.dart';

class SemesterSummaryScreen extends ConsumerStatefulWidget {
  /// True inside the Academics hub, which owns the background, title and back.
  final bool embedded;
  const SemesterSummaryScreen({super.key, this.embedded = false});

  @override
  ConsumerState<SemesterSummaryScreen> createState() => _SemesterSummaryScreenState();
}

class _SemesterSummaryScreenState extends ConsumerState<SemesterSummaryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.semesterSummaryKey,
          steps: OnboardingSteps.semesterSummary,
        );
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// A pull-to-refresh page of one tab.
  Widget _page(List<ProviderOrFamily> refresh, List<Widget> children) => EwuRefresh(
        onRefresh: () async {
          for (final p in refresh) {
            ref.invalidate(p);
          }
          await Future.delayed(const Duration(milliseconds: 300));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, 110),
          children: children,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final profileAsync = ref.watch(currentProfileFutureProvider);
    final policy = ref.watch(userScholarshipPolicyProvider).value;
    final years = ref.watch(academicYearsFutureProvider).value ?? const <AcademicYear>[];
    final awards = ref.watch(awardedScholarshipProvider).value ?? const <ScholarshipAward>[];
    final summaries = ref.watch(allSemesterSummariesProvider).value ?? const [];
    final cgpa = ref.watch(academicTotalsProvider).value?.cgpa ?? profileAsync.value?.cgpa ?? 0;

    final counts = <String, int>{};
    for (final s in summaries) {
      for (final course in s.courses) {
        final g = course is Map ? '${course['grade'] ?? course['Grade'] ?? ''}'.trim().replaceFirst('F*', 'F') : '';
        if (g.isNotEmpty) counts[g] = (counts[g] ?? 0) + 1;
      }
    }
    final graded = GradeDistributionChart.total(counts);
    final passed = graded - (counts['F'] ?? 0);

    return FullGradientScaffold(
      embedded: widget.embedded,
      appBar: AppBar(
        title: widget.embedded ? null : const Text('Results and goals'),
        automaticallyImplyLeading: !widget.embedded,
        toolbarHeight: widget.embedded ? 0 : null,
        bottom: ewuTabBar(context, _tabController, const ['Overview', 'Courses', 'Grades', 'Awards']),
      ),
      body: profileAsync.when(
        loading: () => const ListViewSkeleton(itemCount: 4, itemHeight: 96),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(EwuSpace.xl),
            child: Text(AuthErrorUtils.getFriendlyMessage(e), textAlign: TextAlign.center, style: EwuText.body(c.error)),
          ),
        ),
        data: (profile) => TabBarView(
          controller: _tabController,
          children: [
            _page([
              currentAnalyticsProvider,
              currentProfileFutureProvider,
              currentSemesterMarksProvider,
              academicYearsFutureProvider,
              awardedScholarshipProvider,
              userScholarshipPolicyProvider,
            ], [
              CgpaHeroDialCard(profile: profile, policy: policy, analytics: ref.watch(currentAnalyticsProvider).value),
              EwuHeading('Grades', side: graded == 0 ? null : '$graded courses, $passed passed'),
              if (graded == 0)
                Text('Your grades show here after your first semester.', style: EwuText.body(c.textSecondary))
              else
                GradeDistributionChart(gradeCounts: counts),
              const EwuHeading('Scholarship target'),
              ScholarshipSelectorCard(policy: policy),
              const EwuHeading('Your years'),
              AcademicYearsTimeline(years: years, awards: awards),
            ]),
            _page([currentSemesterMarksProvider], [
              GoalInputGrid(currentMarksAsync: ref.watch(currentSemesterMarksProvider)),
            ]),
            _page([allSemesterSummariesProvider], [
              if (graded > 0) GradeDistributionChart(gradeCounts: counts, title: 'Your $graded grades'),
              GradeScaleReferenceCard(semesterCode: ref.watch(currentSemesterCodeProvider).value ?? termOn(DateTime.now())),
            ]),
            _page([awardedScholarshipProvider, userScholarshipPolicyProvider], [
              AwardsStatusCard(awards: awards, policy: policy, cgpa: cgpa),
            ]),
          ],
        ),
      ),
    );
  }
}
