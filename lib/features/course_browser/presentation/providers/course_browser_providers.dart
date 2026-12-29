import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/data/repos/local_writer.dart';
import '../../../../core/data/sync/scope_catalog.dart';
import '../../../../core/repositories/course_repository.dart';
import '../../../../core/repositories/profile_repository.dart';
import '../../../../core/repositories/auth_repository.dart';
import '../../../../core/providers/academic_providers.dart';
import '../../../../core/models/course_metadata.dart';
import '../../../../core/utils/course_utils.dart';

final courseSearchQueryProvider = StateProvider<String>((ref) => '');

final courseBrowserTabProvider = StateProvider<String>((ref) => 'available');

/// "3.0" to show only courses of that many credits; null for all.
final courseBrowserFilterProvider = StateProvider<String?>((ref) => null);

enum SemesterScope { active, upcoming }

final selectedSemesterScopeProvider = StateProvider<SemesterScope>((ref) => SemesterScope.active);

final currentSemCodeProvider = FutureProvider<String>((ref) async {
  final state = await ref.watch(academicStateProvider.future);
  return state?.currentSemesterCode ?? '';
});

final nextSemCodeProvider = FutureProvider<String>((ref) async {
  final state = await ref.watch(academicStateProvider.future);
  return state?.nextSemesterCode ?? '';
});

final selectedBrowserSemesterCodeProvider = FutureProvider<String>((ref) async {
  final scope = ref.watch(selectedSemesterScopeProvider);
  final state = await ref.watch(academicStateProvider.future);
  if (scope == SemesterScope.upcoming) {
    final next = state?.nextSemesterCode ?? '';
    if (next.isNotEmpty) return next;
  }
  return state?.currentSemesterCode ?? '';
});

/// Course codes the user has in the selected semester (enrollments + manual marks
/// entries), from local data — instant and offline.
final userEnrollmentsProvider = FutureProvider<List<String>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return [];

  final targetSem = await ref.watch(selectedBrowserSemesterCodeProvider.future);
  if (targetSem.isEmpty) return [];
  final scope = ref.watch(selectedSemesterScopeProvider);
  final sem = normSemester(targetSem);

  final enrollments = (await ref.watch(localRowsProvider(('enrollments', sem)).future))
      .where((e) => e['user_id'] == user.id)
      .where((e) => scope != SemesterScope.upcoming || e['status'] == 'upcoming');
  final codes = {for (final e in enrollments) '${e['course_code']}'};

  if (scope != SemesterScope.upcoming) {
    final marks = await ref.watch(localRowsProvider(('semester_course_marks', sem)).future);
    codes.addAll(marks.where((m) => m['user_id'] == user.id).map((m) => '${m['course_code']}'));
  }
  return codes.where((c) => c.isNotEmpty && c != 'null').toList();
});
final browserAvailableCoursesProvider = FutureProvider<List<CourseMetadata>>((ref) async {
  final targetSem = await ref.watch(selectedBrowserSemesterCodeProvider.future);
  if (targetSem.isEmpty) return [];
  
  final completedCourseCodesStr = ref.watch(userProfileProvider.select((profileAsync) {
    return profileAsync.maybeWhen(
      data: (profile) {
        if (profile == null) return '';
        final history = profile.pastHistory;
        final codes = history.where((item) {
          if (item is! Map) return false;
          final grade = (item['grade'] as String?)?.toUpperCase() ?? '';
          // Only exclude if they have a real passing grade
          // If it's W, F, R, or empty, they might need to retake it
          return grade.isNotEmpty && 
                 grade != 'W' && 
                 grade != 'F' && 
                 grade != 'R' && 
                 grade != 'I' &&
                 grade != 'X';
        }).map((item) => (item['course_code'] as String?)?.toUpperCase() ?? '').toList();
        codes.sort();
        return codes.join(',');
      },
      orElse: () => '',
    );
  }));
  final completedCourseCodes = completedCourseCodesStr.split(',').where((e) => e.isNotEmpty).toSet();

  final allCourses = await ref.watch(semesterCoursesProvider(targetSem).future);
  return allCourses.where((course) => !completedCourseCodes.contains(course.code.toUpperCase())).toList();
});

/// Courses open in the selected semester that match the search and the credits.
/// A search also finds courses the student already passed.
final availableCoursesProvider = FutureProvider<List<CourseMetadata>>((ref) async {
  final query = ref.watch(courseSearchQueryProvider).trim();
  final credits = double.tryParse(ref.watch(courseBrowserFilterProvider) ?? '');
  final found = query.length > 1
      ? await ref.watch(courseRepositoryProvider).searchCourses(query)
      : await ref.watch(browserAvailableCoursesProvider.future);
  return [for (final c in found) if (credits == null || c.creditVal == credits) c];
});

/// The student's own courses of the selected semester that match the search.
final takenCoursesProvider = FutureProvider<List<CourseMetadata>>((ref) async {
  final codes = await ref.watch(userEnrollmentsProvider.future);
  final query = ref.watch(courseSearchQueryProvider).trim().toUpperCase();
  final all = await ref.watch(allCoursesProvider.future);
  return [
    for (final code in codes)
      // A course the catalog does not have (yet) still shows, under its code.
      if (all.where((m) => CourseUtils.areEquivalent(m.code, code)).firstOrNull ??
              CourseMetadata(code: code, name: CourseUtils.getCourseTitle(code), creditVal: 3)
          case final m when query.isEmpty || m.code.toUpperCase().contains(query) || m.name.toUpperCase().contains(query))
        m,
  ];
});

/// The user's enrollments in the selected semester with section time/room/faculty,
/// from local data. Rows with `_pending: true` are queued offline and not yet confirmed.
final userEnrollmentDetailsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return [];

  final targetSem = await ref.watch(selectedBrowserSemesterCodeProvider.future);
  if (targetSem.isEmpty) return [];
  final scope = ref.watch(selectedSemesterScopeProvider);
  final sem = normSemester(targetSem);

  final enrollments = (await ref.watch(localRowsProvider(('enrollments', sem)).future))
      .where((e) => e['user_id'] == user.id)
      .where((e) => scope != SemesterScope.upcoming || e['status'] == 'upcoming')
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  if (enrollments.isEmpty) return enrollments;

  final sections = {
    for (final s in await ref.watch(localRowsProvider(('courses_$sem', null)).future)) '${s['id']}': s,
  };
  for (final enr in enrollments) {
    final sec = sections['${enr['section_id']}'];
    if (sec == null) continue;
    enr['faculty_initial'] = sec['faculty_initials'];
    final sched = sec['schedule_data'];
    if (sched is List && sched.isNotEmpty) {
      // "R 10:10 AM-11:40 AM, ...": what the clash check reads.
      enr['timing'] = [
        for (final s in sched.whereType<Map>())
          '${s['day'] ?? ''} ${s['startTime'] ?? s['start_time'] ?? ''}-${s['endTime'] ?? s['end_time'] ?? ''}',
      ].join(', ');
      enr['room'] = (sched.first as Map)['room'];
    }
  }
  return enrollments;
});