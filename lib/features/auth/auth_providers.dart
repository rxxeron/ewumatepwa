import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/data_providers.dart';
import '../../core/data/repos/local_writer.dart';
import '../../core/data/sync/scope_catalog.dart';
import '../../core/models/profile.dart';
import '../../core/utils/course_utils.dart';

/// The signed-in user's profile, from the local database (offline-first).
/// Emits null while signed out, and also before the very first sync of a new
/// device — use [userDataReadyProvider] to tell "not downloaded yet" from "no profile".
final profileProvider = StreamProvider<Profile?>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(appDatabaseProvider).watchRow('profiles', uid).map((j) {
    if (j == null) return null;
    try {
      return Profile.fromJson(j);
    } catch (e) {
      if (kDebugMode) debugPrint('[profileProvider] bad local profile row: $e');
      return null;
    }
  });
});

/// True once the user's own data has been downloaded at least once on this
/// device (or imported from the previous app version's cache).
final userDataReadyProvider = StreamProvider<bool>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return Stream.value(false);
  final db = ref.watch(appDatabaseProvider);
  final scope = ScopeCatalog.userScope(uid);
  return (db.select(db.syncScopes)..where((t) => t.scope.equals(scope)))
      .watchSingleOrNull()
      .map((s) => s?.cursor != null);
});

final authStateProvider = StreamProvider<AuthState>((ref) async* {
  final client = Supabase.instance.client;
  yield AuthState(AuthChangeEvent.initialSession, client.auth.currentSession);
  yield* client.auth.onAuthStateChange;
});

/// Must the student submit grades before using the app? Computed from local
/// enrollments + active semester, so it is instant and works offline.
final requiresGradeEntryProvider = FutureProvider<bool>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return false;

  final profile = await ref.watch(profileProvider.future);
  if (profile == null) return false;
  final semesters = await ref.watch(localRowsProvider(('active_semester', null)).future);
  final enrollments = await ref.watch(localRowsProvider(('enrollments', null)).future);

  final completed = await ref.watch(localRowsProvider(('completed_courses', null)).future);

  return computeRequiresGradeEntry(
    track: CourseUtils.normalizeTrack(profile.track ?? profile.semesterType),
    activeSemesters: semesters,
    enrollments: enrollments,
    completedCourses: completed,
    now: DateTime.now(),
  );
});

/// Same rule as the previous online check, on local rows. Semester codes are
/// compared in canonical form ("Fall 2026" == "fall2026").
@visibleForTesting
bool computeRequiresGradeEntry({
  required String track,
  required List<Map<String, dynamic>> activeSemesters,
  required List<Map<String, dynamic>> enrollments,
  List<Map<String, dynamic>> completedCourses = const [],
  required DateTime now,
}) =>
    enrollmentsNeedingGrades(
      track: track,
      active: activeSemesters.where((r) => r['track'] == track).firstOrNull,
      enrollments: enrollments,
      completedCourses: completedCourses,
      now: now,
    ).isNotEmpty;

/// The courses the student must give a grade for:
/// - every past course still marked `enrolled`;
/// - courses of the semester that just ended which the semester switch marked
///   `completed` without a grade (older ones are left alone);
/// - this semester's courses, once [gradeEntryOpen].
/// A course already in [completedCourses] for that semester is never asked again.
List<Map<String, dynamic>> enrollmentsNeedingGrades({
  required String track,
  required Map<String, dynamic>? active,
  required List<Map<String, dynamic>> enrollments,
  required List<Map<String, dynamic>> completedCourses,
  required DateTime now,
}) {
  if (active == null) return const [];
  final activeCode = normSemester(active['current_semester_code'] as String?);
  final nextCode = active['next_semester_code'] as String?;

  String key(Map<String, dynamic> r) =>
      '${normSemester(r['semester_code'] as String?)}|${catalogCourse('${r['course_code'] ?? ''}')}';
  final graded = {for (final c in completedCourses) key(c)};
  final justEnded = previousSemester(activeCode, biSemester: CourseUtils.isBiTrack(track));
  final open = gradeEntryOpen(active, now);

  return [
    for (final e in enrollments)
      if (e['grade'] == null && (e['course_code'] == null || !graded.contains(key(e))))
        if (switch (e['status']) {
          'enrolled' => isPastSemester(e['semester_code'] as String?, activeCode, nextSemester: nextCode) ||
              (open && normSemester(e['semester_code'] as String?) == activeCode),
          'completed' => justEnded != null && normSemester(e['semester_code'] as String?) == justEnded,
          _ => false,
        })
          e,
  ];
}

/// Students are asked for the current semester's grades once faculty grade
/// submission is over: from the day after `grade_submission_deadline`
/// (or `grade_submission_start` when no deadline is set).
bool gradeEntryOpen(Map<String, dynamic>? active, DateTime now) {
  if (active == null) return false;
  final d = DateTime.tryParse('${active['grade_submission_deadline'] ?? active['grade_submission_start']}');
  if (d == null) return false;
  return !now.isBefore(DateTime(d.year, d.month, d.day + 1));
}
