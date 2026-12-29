import '../../../core/utils/course_utils.dart';
import '../../../core/widgets/app_feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/academics/academic_stats.dart' show computeAcademicStats;
import '../../../core/models/course_metadata.dart';
import '../../../core/repositories/course_repository.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/marks_needed.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/services/cache_service.dart';
import '../../../core/utils/grade_helper.dart';
import '../../semester_progress/semester_summary_providers.dart';
import '../../../core/models/grade_scale.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/data/data_providers.dart';
import '../../../core/repositories/academic_data_repository.dart';
import '../../auth/auth_providers.dart';
import '../../advising/advising_routes.dart';
import '../../../core/widgets/ewu_campus.dart';

// Provides the list of enrollments needing grades (filtered by blocking logic)
final pendingGradesProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final user = ref.read(currentUserProvider);
  if (user == null) return [];

  final profile = await ref.watch(profileProvider.future);
  if (profile == null) return [];

  final cache = ref.read(cacheServiceProvider);
  final cacheKey = 'pending_grades_${user.id}';

  try {
    // 1. Fetch Active Semester configuration
    final track = CourseUtils.normalizeTrack(profile.track ?? profile.semesterType);

    final data = ref.read(academicDataRepositoryProvider);
    final activeSemRes = await data.activeSemester(track);

    final enrollments = await data.myEnrollments();
    // Without the semester's settings only courses still marked enrolled are certain.
    final filteredData = activeSemRes == null
        ? enrollments.where((r) => r['status'] == 'enrolled' && r['grade'] == null).toList()
        : enrollmentsNeedingGrades(
            track: track,
            active: activeSemRes,
            enrollments: enrollments,
            completedCourses: await data.myCompletedCourses(),
            now: DateTime.now(),
          );

    cache.setMapData('dashboard_box', cacheKey, {'data': filteredData});
    return filteredData;
  } catch (e) {
    if (kDebugMode) debugPrint('[GradeEntry] Pending grades fallback: $e');
    final cached = cache.getMapData('dashboard_box', cacheKey);
    if (cached != null && cached['data'] != null) {
      return List<Map<String, dynamic>>.from(cached['data']);
    }
    return [];
  }
});

class GradeEntryScreen extends ConsumerStatefulWidget {
  const GradeEntryScreen({super.key});

  @override
  ConsumerState<GradeEntryScreen> createState() => _GradeEntryScreenState();
}

class _GradeEntryScreenState extends ConsumerState<GradeEntryScreen> {
  final Map<String, String> _selectedGrades = {};
  bool _isSaving = false;

  double _getDynamicGradePoint(String grade, List<GradeScale> scale, String semesterCode) {
    final policy = GradeHelper.getPolicyForSemester(semesterCode);
    final entry = scale.where((s) => s.grade == grade && s.policy == policy).firstOrNull;
    
    if (entry != null) return entry.point;
    
    // Fallback to GradeHelper if not found in DB list
    return GradeHelper.getGradePoint(grade, semesterCode: semesterCode);
  }

  Future<void> _submitGrades(List<Map<String, dynamic>> pendingGrades, List<GradeScale> scale) async {
    if (_selectedGrades.length < pendingGrades.length) {
      showAppSnackBar(context, 'Please select a grade for all courses.', kind: AppSnackKind.warning);
      return;
    }

    setState(() => _isSaving = true);
    final academicData = ref.read(academicDataRepositoryProvider);
    final sync = ref.read(syncCoordinatorProvider);

    try {
      for (final enrollment in pendingGrades) {
        final eid = '${enrollment['id']}';
        final grade = _selectedGrades[eid];
        if (grade == null) continue;

        // Through the outbox: the local row changes at once and the server
        // update is sent by the sync below (or the next one, if offline).
        await academicData.setEnrollmentGrade(
              eid,
              grade: grade,
              gradePoints: _getDynamicGradePoint(grade, scale, enrollment['semester_code'] ?? ''),
            );
      }

      // Sync local Drift before routing to '/' so requiresGradeEntryProvider sees updated grades.
      try {
        await sync?.syncNow(force: true).timeout(const Duration(seconds: 10));
      } catch (_) {}

      if (mounted) {
        ref.invalidate(pendingGradesProvider);
        ref.invalidate(requiresGradeEntryProvider);
        // Go back to auth check
        context.go('/');
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openPortal() async {
    await context.push(AdvisingHub.tab(AdvisingHubTab.portal));
    if (mounted) ref.invalidate(pendingGradesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingGradesProvider);
    final scale = ref.watch(gradeScaleListProvider);
    final error = pending.error ?? scale.error;
    if (error != null && !(pending.hasValue && scale.hasValue)) {
      return EwuFormPage(
        title: 'Final grades',
        bottom: [EwuPillButton(label: 'Try again', height: 52, onPressed: () => ref.invalidate(pendingGradesProvider))],
        children: [
          EwuEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load your courses',
            subtitle: AuthErrorUtils.getFriendlyMessage(error),
          ),
        ],
      );
    }
    final courses = pending.value, grades = scale.value;
    if (courses == null || grades == null) return const FullGradientScaffold(body: EwuLoading());
    if (courses.isEmpty) {
      return EwuFormPage(
        title: 'Final grades',
        bottom: const [],
        children: [
          const SizedBox(height: 60),
          EwuEmptyState(
            icon: Icons.done_all_rounded,
            title: 'Every grade is in',
            subtitle: 'Nothing to add right now.',
            actionLabel: 'Go to Home',
            onAction: () => context.go('/dashboard'),
          ),
        ],
      );
    }
    return FinalGradesForm(
      courses: courses,
      scale: grades,
      picked: _selectedGrades,
      saving: _isSaving,
      onPick: (id, grade) => setState(() => _selectedGrades[id] = grade),
      onSave: () => _submitGrades(courses, grades),
      onPortal: _openPortal,
    );
  }
}

/// CGPA once the picked grades are added to the finished courses; null while
/// none is picked. The key is one `course|semester|grade` per line: text, so
/// the same picks are the same provider on every rebuild.
final cgpaWithGradesProvider = FutureProvider.autoDispose.family<double?, String>((ref, picks) async {
  final uid = ref.watch(currentUserProvider)?.id;
  if (uid == null || picks.isEmpty) return null;
  final done = await ref.watch(academicDataRepositoryProvider).myCompletedCourses();
  final credits = {for (final m in await ref.watch(allCoursesProvider.future)) normCourse(m.code): m.creditVal};
  return computeAcademicStats(uid, [
    ...done,
    for (final [code, semester, grade] in picks.split('\n').map((l) => l.split('|')))
      {
        'user_id': uid,
        'course_code': code,
        'semester_code': semester,
        'grade': grade,
        'credits': credits[normCourse(code)] ?? 3.0,
        'grade_point': GradeHelper.getGradePoint(grade, semesterCode: semester),
      },
  ]).totals.cgpa;
});

/// One grade for each course that is still waiting for one.
class FinalGradesForm extends ConsumerWidget {
  final List<Map<String, dynamic>> courses;
  final List<GradeScale> scale;
  final Map<String, String> picked;
  final bool saving;
  final void Function(String id, String grade) onPick;
  final VoidCallback onSave;
  final VoidCallback onPortal;
  const FinalGradesForm({
    super.key,
    required this.courses,
    required this.scale,
    required this.picked,
    required this.saving,
    required this.onPick,
    required this.onSave,
    required this.onPortal,
  });

  List<String> _gradesFor(String semester) {
    final policy = GradeHelper.getPolicyForSemester(semester);
    final order = [...GradeHelper.gradesFor(policy), 'W', 'I', 'R'];
    final served = {for (final s in scale) if (s.policy == policy) s.grade};
    return {...order, ...served}.toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    final meta = {for (final m in ref.watch(allCoursesProvider).value ?? const <CourseMetadata>[]) normCourse(m.code): m};
    final semesters = {for (final e in courses) semesterLabel('${e['semester_code'] ?? ''}')};
    final one = semesters.length == 1 ? semesters.first : null;
    final cgpa = ref
        .watch(cgpaWithGradesProvider([
          for (final e in courses)
            if (picked['${e['id']}'] case final g?) '${e['course_code']}|${e['semester_code']}|$g',
        ].join('\n')))
        .value;
    final missing = courses.where((e) => picked['${e['id']}'] == null).length;

    return FullGradientScaffold(
      appBar: AppBar(title: Text(one == null ? 'Final grades' : '$one grades'), automaticallyImplyLeading: false),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
                children: [
                  Text('Add your final grades', style: EwuText.display(c.textPrimary)),
                  const SizedBox(height: EwuSpace.xs),
                  Text('Your CGPA and next courses depend on them.', style: EwuText.body(c.textSecondary)),
                  const SizedBox(height: EwuSpace.md),
                  EwuGroup(
                    children: [
                      for (final e in courses)
                        () {
                          final id = '${e['id']}', code = '${e['course_code'] ?? ''}', semester = '${e['semester_code'] ?? ''}';
                          final m = meta[normCourse(code)];
                          final grade = picked[id];
                          return PopupMenuButton<String>(
                            tooltip: 'Grade for $code',
                            initialValue: grade,
                            enabled: !saving,
                            position: PopupMenuPosition.under,
                            onSelected: (g) => onPick(id, g),
                            itemBuilder: (_) => [for (final g in _gradesFor(semester)) PopupMenuItem(value: g, child: Text(g))],
                            child: EwuRow(
                              title: m?.name ?? code,
                              subtitle: [
                                if (m != null) code,
                                if (m != null) '${MarksNeeded.number(m.creditVal)} credits',
                                if (one == null) semesterLabel(semester),
                              ].join(', '),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(grade ?? 'Choose',
                                      style: grade == null
                                          ? EwuText.body(c.accent, weight: FontWeight.w600)
                                          : EwuText.headline(c.textPrimary)),
                                  const SizedBox(width: 4),
                                  Icon(Icons.expand_more_rounded, size: 20, color: c.textMuted),
                                ],
                              ),
                            ),
                          );
                        }(),
                    ],
                  ),
                  if (cgpa != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, EwuSpace.md, 4, 0),
                      child: Row(
                        children: [
                          Expanded(child: Text('CGPA with these grades', style: EwuText.body(c.textSecondary))),
                          Text(cgpa.toStringAsFixed(2), style: EwuText.title(c.textPrimary, tabular: true)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EwuPillButton(
                    label: missing == 0 ? 'Save grades' : '$missing left to choose',
                    height: 52,
                    isLoading: saving,
                    onPressed: saving || missing > 0 ? null : onSave,
                  ),
                  const SizedBox(height: EwuSpace.sm),
                  EwuPillButton(
                    label: 'Fetch from the portal',
                    height: 52,
                    variant: EwuButtonVariant.secondary,
                    onPressed: saving ? null : onPortal,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
