import 'package:ewumate/core/utils/normalize.dart';
import 'package:ewumate/core/academics/academic_stats_providers.dart';
import 'dart:async';
import '../../../core/widgets/animations/skeleton_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/core/repositories/progress_repository.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/models/semester_summary.dart';
import 'package:ewumate/core/utils/course_utils.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/glass_kit.dart';
import 'widgets/degree_hero_card.dart';
import '../academics_screen.dart';
import '../../semester_progress/semester_summary_providers.dart' show userScholarshipPolicyProvider;
import '../../semester_progress/widgets/summary/cgpa_hero_dial_card.dart' show standingFor;
import '../../../core/models/course_metadata.dart';
import '../../../core/repositories/course_repository.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/marks_needed.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_stats.dart';
import 'widgets/degree_milestones_card.dart';
import 'widgets/degree_academic_history_list.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../onboarding/onboarding_routes.dart';
import '../../../core/widgets/ewu_campus.dart';

class DegreeProgressScreen extends ConsumerStatefulWidget {
  /// True inside the Academics hub, which owns the background, title and back.
  final bool embedded;
  const DegreeProgressScreen({super.key, this.embedded = false});

  @override
  ConsumerState<DegreeProgressScreen> createState() => _DegreeProgressScreenState();
}

class _DegreeProgressScreenState extends ConsumerState<DegreeProgressScreen> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // No polling: this screen's data is local and updates when the sync engine pulls a change.

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.degreeProgressKey,
          steps: OnboardingSteps.degreeProgress,
        );
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final user = Supabase.instance.client.auth.currentUser;
    final userId = user?.id;

    if (userId == null) {
      return FullGradientScaffold(
          embedded: widget.embedded,
        body: Center(
          child: Text(
            'User not found.',
            style: GoogleFonts.sora(color: colors.textSecondary),
          ),
        ),
      );
    }

    final profileStream = ref.watch(profileRepositoryProvider).streamProfile(userId);
    final semesterSummariesAsync = ref.watch(allSemesterSummariesProvider);

    return FullGradientScaffold(
          embedded: widget.embedded,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        toolbarHeight: widget.embedded ? 44 : null,
        titleSpacing: widget.embedded ? EwuSpace.lg : null,
        title: Text(
          widget.embedded ? 'Your degree' : 'Degree Progress',
          style: widget.embedded ? EwuText.headline(colors.textPrimary) : null,
        ),
        actions: [
          TextButton(
            onPressed: () async {
              HapticFeedback.lightImpact();
              await context.push(OnboardingRoutes.editCourses);
              if (!context.mounted) return;
              ref.invalidate(allSemesterSummariesProvider);
              ref.invalidate(academicStateProvider);
            },
            child: Text('Edit courses', style: EwuText.label(colors.accent)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: EwuRefresh(
        onRefresh: () async {
          ref.invalidate(profileRepositoryProvider);
          ref.invalidate(allSemesterSummariesProvider);
          ref.invalidate(academicStateProvider);
          await Future.delayed(const Duration(milliseconds: 400));
        },
        child: StreamBuilder<Profile?>(
          stream: profileStream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const ListViewSkeleton(itemCount: 4, itemHeight: 96);
            }

            final profile = snapshot.data;
            if (profile == null) {
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: 500,
                  child: Center(
                    child: Text(
                      'Profile not found.',
                      style: GoogleFonts.sora(color: colors.textSecondary),
                    ),
                  ),
                ),
              );
            }

            final summariesRaw = (semesterSummariesAsync is AsyncData)
                ? (semesterSummariesAsync as AsyncData<List<SemesterSummary>>).value
                : <SemesterSummary>[];

            final int semestersCount = summariesRaw.length;
            // Computed on the device from completed courses (A4); the profile's
            // server values only until those are stored locally.
            final totals = ref.watch(academicTotalsProvider).value;
            final double earnedCredits = totals?.creditsEarned ?? profile.totalCreditsEarned ?? 0.0;
            final int coursesDone = totals?.coursesCompleted ?? profile.totalCoursesCompleted;

            final programDetailsAsync = profile.programCode != null
                ? ref.watch(programDetailsProvider(profile.programCode!))
                : const AsyncData<Map<String, dynamic>?>(null);

            double requiredCredits = (programDetailsAsync.value?['total_degree_credits'] as num?)?.toDouble() ?? 140.0;

            // SPECIAL CASE: BBA curriculum credit adjustment based on admitted semester
            if (profile.programCode?.toUpperCase() == 'BBA') {
              if (CourseUtils.isSemesterBeforeSpring2025(profile.admittedSemester)) {
                requiredCredits = 123.0;
              } else {
                requiredCredits = 130.0;
              }
            }
            final String programName = programDetailsAsync.value?['name'] ?? profile.programCode ?? 'Undergraduate Program';

            final academicState = ref.watch(academicStateProvider).value;
            final String currentTrack = (academicState?.track ?? '').startsWith('graduate') ? 'Graduate Track' : CourseUtils.isBiTrack(academicState?.track) ? 'Bi-Semester Track' : 'Tri-Semester Track';
            final String? runningSemesterCode = academicState?.currentSemesterCode;
            final String? upcomingSemesterCode = academicState?.nextSemesterCode;

            // Chronological sort for display, filtering out running & upcoming
            final summaries = summariesRaw
                .where((s) =>
                    normSemester(s.semesterCode) != normSemester(runningSemesterCode) &&
                    normSemester(s.semesterCode) != normSemester(upcomingSemesterCode))
                .toList();

            // Newest first.
            summaries.sort((a, b) => (semesterOrder(b.semesterCode) ?? 0).compareTo(semesterOrder(a.semesterCode) ?? 0));

            // Accurate remaining semesters based on degree curriculum
            final int totalDegreeSemesters = CourseUtils.isBiTrack(academicState?.track) ? 8 : 12;
            final int remainingSemesters = (totalDegreeSemesters - semestersCount).clamp(0, totalDegreeSemesters);
            final double cgpa = totals?.cgpa ?? profile.cgpa ?? 0.0;
            final names = {
              for (final m in ref.watch(allCoursesProvider).value ?? const <CourseMetadata>[]) normCourse(m.code): m.name,
            };

            return ListView(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, 110),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                DegreeHeroCard(
                  earnedCredits: earnedCredits,
                  requiredCredits: requiredCredits,
                  coursesDone: coursesDone,
                  programName: programName,
                  track: currentTrack,
                ),
                const SizedBox(height: EwuSpace.sm),
                EwuStatGrid([
                  (MarksNeeded.number(earnedCredits), 'credits done'),
                  (MarksNeeded.number((requiredCredits - earnedCredits).clamp(0.0, requiredCredits)), 'credits left'),
                  ('$semestersCount', 'semesters done'),
                  ('about $remainingSemesters', 'semesters left'),
                ]),
                const EwuHeading('Milestones'),
                DegreeMilestonesCard(progress: requiredCredits > 0 ? earnedCredits / requiredCredits : 0),
                const SizedBox(height: EwuSpace.sm),
                EwuGroup(
                  children: [
                    EwuRow(
                      title: 'CGPA',
                      subtitle: standingFor(cgpa, ref.watch(userScholarshipPolicyProvider).value),
                      trailing: Text(cgpa.toStringAsFixed(2), style: EwuText.title(colors.textPrimary, tabular: true)),
                    ),
                    EwuRow(
                      title: 'Semester goals',
                      subtitle: 'Grades and scholarship',
                      onTap: () => context.push(AcademicsRoutes.tab(AcademicsTab.results)),
                      trailing: EwuRow.chevron(context),
                    ),
                  ],
                ),
                if (summaries.isNotEmpty) ...[
                  const EwuHeading('Course history'),
                  DegreeAcademicHistoryList(summaries: summaries, courseNames: names),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
