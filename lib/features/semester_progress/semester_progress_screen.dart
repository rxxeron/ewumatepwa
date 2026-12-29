import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/utils/normalize.dart';
import '../academics/academics_screen.dart';
import '../../core/widgets/animations/skeleton_loader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:async';

import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/course_repository.dart';
import '../../core/providers/scaffold_provider.dart';
import '../../core/providers/academic_providers.dart';
import '../../core/models/semester_course_marks.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/ewu_theme_extension.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/primitives/ewu_empty_state.dart';
import '../../core/models/course_metadata.dart';
import '../../core/utils/error_utils.dart';
import '../../core/utils/refresh_utils.dart';
import '../../core/widgets/onboarding_overlay.dart';
import '../../core/constants/onboarding_steps.dart';
import '../../core/data/sync/scope_catalog.dart';
import 'semester_options.dart';
import 'semester_progress_repository.dart';
import 'course_progress_detail_screen.dart';
import 'widgets/course_progress_card.dart';
import '../../core/widgets/ewu_campus.dart';
import '../../core/widgets/primitives/ewu_surface_card.dart';
import '../../core/theme/ewu_tokens.dart';

class SemesterProgressScreen extends ConsumerStatefulWidget {
  /// True inside the Academics hub, which owns the background, title and back.
  final bool embedded;
  const SemesterProgressScreen({super.key, this.embedded = false});

  @override
  ConsumerState<SemesterProgressScreen> createState() => _SemesterProgressScreenState();
}

class _SemesterProgressScreenState extends ConsumerState<SemesterProgressScreen> {
  String? _overrideSemesterCode;

  @override
  void initState() {
    super.initState();
    // No polling / queue loop here any more: marks are local and the sync engine sends queued edits.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.semesterProgressKey,
          steps: OnboardingSteps.semesterProgress,
        );
      }
    });
  }

  String _formatSemesterTitle(String raw) {
    return semesterLabel(raw);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final allMeta = ref.watch(allCoursesProvider).value ?? [];
    final currentSemAsync = ref.watch(currentSemesterCodeProvider);
    final semesterOptionsAsync = ref.watch(studentSemestersProvider);

    return currentSemAsync.when(
      data: (defaultSemCode) {
        final activeSemCode = _overrideSemesterCode ?? defaultSemCode;
        if (activeSemCode == null) {
          return FullGradientScaffold(
          embedded: widget.embedded,
            body: Center(
              child: Text(
                'No active semester found.',
                style: GoogleFonts.sora(color: colors.textSecondary),
              ),
            ),
          );
        }
        
        final user = ref.read(currentUserProvider);
        if (user == null) return const SizedBox.shrink();

        final progressAsync = ref.watch(semesterProgressDataProvider(activeSemCode));

        return FullGradientScaffold(
          embedded: widget.embedded,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            automaticallyImplyLeading: !widget.embedded,
            toolbarHeight: widget.embedded ? 44 : null,
            leading: widget.embedded
                ? null
                : IconButton(
                    icon: Icon(Icons.menu_rounded, color: colors.textPrimary),
                    onPressed: () => ref.read(scaffoldKeyProvider).currentState?.openDrawer(),
                  ),
            centerTitle: false,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.embedded) Text(
                  'Academic Progress',
                  style: GoogleFonts.sora(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                // Interactive Semester Selector Pill
                GestureDetector(
                  onTap: () => _showSemesterPicker(
                    context, 
                    activeSemCode, 
                    semesterOptionsAsync.value ?? const [],
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.surfaceNavyBlue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _formatSemesterTitle(activeSemCode),
                          style: GoogleFonts.inter(
                            color: colors.primaryCyan,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 14,
                          color: colors.primaryCyan,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.refresh_rounded, color: colors.textPrimary),
                onPressed: () async {
                  HapticFeedback.lightImpact();
                  await RefreshUtils.syncNow(ref);
                  if (!context.mounted) return;
                  RefreshUtils.refreshAcademicData(ref);
                  ref.invalidate(semesterProgressDataProvider(activeSemCode));
                },
              ),
            ],
          ),
          body: progressAsync.when(
            data: (courses) {
              // Calculate status metrics across enrolled courses
              int needsWork = 0;

              for (final c in courses) {
                final safe = Map<String, dynamic>.from(c);
                safe['id'] ??= 'fallback';
                safe['user_id'] ??= user.id;
                safe['semester_code'] ??= activeSemCode;
                safe['course_code'] ??= c['course_code'] ?? '';
                final model = SemesterCourseMarks.fromJson(safe);
                if (model.needsWork) needsWork++;
              }

              return EwuRefresh(
                onRefresh: () async {
                  await RefreshUtils.syncNow(ref);
                  if (!context.mounted) return;
                  RefreshUtils.refreshAcademicData(ref);
                  ref.invalidate(semesterProgressDataProvider(activeSemCode));
                },
                child: courses.isEmpty
                    ? SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SizedBox(
                          height: MediaQuery.of(context).size.height * 0.7,
                          child: Center(
                            child: isFinishedSemester(activeSemCode, currentSemAsync.value)
                                ? EwuEmptyState(
                                    title: '${semesterLabel(activeSemCode)} is finished',
                                    subtitle: 'Its courses and grades are in your course history.',
                                    icon: Icons.done_all_rounded,
                                    actionLabel: 'See my degree',
                                    onAction: () => context.go(AcademicsRoutes.tab(AcademicsTab.degree)),
                                  )
                                : EwuEmptyState(
                              title: 'No courses this semester',
                              subtitle: 'Bring them in from the portal, or add them in the Course Browser.',
                              icon: Icons.school_outlined,
                              actionLabel: 'Sync now',
                              onAction: () async {
                                await RefreshUtils.syncNow(ref);
                  if (!context.mounted) return;
                                RefreshUtils.refreshAcademicData(ref);
                                ref.invalidate(semesterProgressDataProvider(activeSemCode));
                              },
                            ),
                          ),
                        ),
                      )
                    : CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            sliver: SliverToBoxAdapter(
                              child: EwuSurfaceCard(
                                child: Row(
                                  children: [
                                    _count(colors, courses.length, courses.length == 1 ? 'course' : 'courses'),
                                    _count(colors, courses.length - needsWork, 'on track'),
                                    _count(colors, needsWork, 'needs work'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                            sliver: SliverToBoxAdapter(
                              child: Text('Your courses', style: EwuText.headline(colors.textPrimary)),
                            ),
                          ),
                          // Course Progress Cards (two in a row on a phone)
                          SliverLayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.crossAxisExtent;
                              final int crossAxisCount = width > 900 ? 4 : (width > 600 ? 3 : 2);
                              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                              return SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                                sliver: SliverGrid(
                                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: crossAxisCount,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    mainAxisExtent: 196 * textScale.clamp(1.0, 1.8),
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final course = courses[index];
                                      final code = course['course_code'] ?? 'Course';
                                      final meta = allMeta.where((m) => m.code == code).firstOrNull;
                                      Future<void> openDetail() async {
                                        await Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => CourseProgressDetailScreen(
                                              courseData: course,
                                              semesterCode: activeSemCode,
                                            ),
                                          ),
                                        );
                                      }

                                      if (meta != null) {
                                        return CourseProgressCard(
                                          courseData: course,
                                          courseName: meta.name,
                                          onTap: openDetail,
                                        );
                                      }

                                      return FutureBuilder<List<CourseMetadata>>(
                                        future: ref.read(courseRepositoryProvider).searchCourses(code),
                                        builder: (context, metaSnapshot) {
                                          final foundMeta = metaSnapshot.data?.firstOrNull;
                                          return CourseProgressCard(
                                            courseData: course,
                                            courseName: foundMeta?.name ?? '',
                                            onTap: openDetail,
                                          );
                                        },
                                      );
                                    },
                                    childCount: courses.length,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
              );
            },
            loading: () => const EwuLoading(),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Text(
                  AuthErrorUtils.getFriendlyMessage(e),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.sora(color: AppColors.error),
                ),
              ),
            ),
          ),
        );
      },
      loading: () => FullGradientScaffold(
          embedded: widget.embedded,
        body: const ListViewSkeleton(itemCount: 4, itemHeight: 96),
      ),
      error: (e, _) => FullGradientScaffold(
          embedded: widget.embedded,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Text(
              AuthErrorUtils.getFriendlyMessage(e),
              textAlign: TextAlign.center,
              style: GoogleFonts.sora(color: AppColors.error),
            ),
          ),
        ),
      ),
    );
  }

  Widget _count(EwuColors colors, int value, String label) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$value', style: EwuText.title(colors.textPrimary, tabular: true)),
            Text(label, style: EwuText.label(colors.textSecondary, weight: FontWeight.w400)),
          ],
        ),
      );

  void _showSemesterPicker(
    BuildContext context,
    String currentCode,
    List<String> studentSemesters,
  ) {
    final colors = context.ewuColors;
    final current = normSemester(currentCode);
    // The student's semesters (already normalized, newest first); keep the
    // shown semester in the list even before its rows have synced.
    final sorted = studentSemesterOptions(
      [for (final s in studentSemesters) {'semester_code': s}],
      current: current,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          decoration: BoxDecoration(
            color: AppColors.surfaceNavyBlue,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: context.ewuColors.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Select Semester',
                style: GoogleFonts.sora(
                  color: context.ewuColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(ctx).bottom),
                  itemCount: sorted.length,
                  itemBuilder: (_, i) {
                    final code = sorted[i];
                    final isSelected = code == current;
                    return ListTile(
                      title: Text(
                        semesterLabel(code),
                        style: GoogleFonts.sora(
                          color: isSelected ? colors.primaryCyan : context.ewuColors.textPrimary,
                          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(Icons.check_circle_rounded, color: colors.primaryCyan)
                          : null,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      onTap: () {
                        setState(() => _overrideSemesterCode = code);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
