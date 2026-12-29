import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_providers.dart';
import '../data/data_providers.dart';
import '../data/repos/local_writer.dart';
import '../models/semester_analytics.dart';
import '../providers/academic_providers.dart';
import '../utils/normalize.dart';
import 'academic_stats.dart';

export 'academic_stats.dart' show AcademicStats, AcademicTotals;

bool _mine(Map<String, dynamic> r, String uid) => r['user_id'] == null || r['user_id'] == uid;

/// The signed-in student's completed courses from the local database.
final _localCompletedProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  final rows = await ref.watch(localRowsProvider(('completed_courses', null)).future);
  return [for (final r in rows) if (_mine(r, uid)) r];
});

final _gradeScaleProvider = FutureProvider<GradeScale>((ref) async =>
    gradeScaleFromRows(await ref.watch(localRowsProvider(('grade_scale', null)).future)));

/// Semester summaries and totals computed on the device, or null when no
/// completed courses are stored locally yet (readers then fall back to the
/// server's tables).
final localAcademicStatsProvider = FutureProvider<AcademicStats?>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  final rows = await ref.watch(_localCompletedProvider.future);
  if (uid == null || rows.isEmpty) return null;
  return computeAcademicStats(uid, rows, scale: await ref.watch(_gradeScaleProvider.future));
});

/// CGPA, earned credits and completed courses: computed on the device, or the
/// profile's server-maintained values when nothing is stored locally.
final academicTotalsProvider = FutureProvider<AcademicTotals>((ref) async {
  final local = await ref.watch(localAcademicStatsProvider.future);
  if (local != null) return local.totals;
  final profile = await ref.watch(profileProvider.future);
  return AcademicTotals(
    cgpa: profile?.cgpa ?? 0,
    creditsEarned: profile?.totalCreditsEarned ?? 0,
    coursesCompleted: profile?.totalCoursesCompleted ?? 0,
  );
});

/// Live analytics of one semester computed on the device, or null when the
/// student has neither completed courses nor enrollments stored locally.
final localSemesterAnalyticsProvider =
    FutureProvider.family<SemesterAnalytics?, String>((ref, semesterCode) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  final completed = await ref.watch(_localCompletedProvider.future);
  final enrollments = [
    for (final r in await ref.watch(localRowsProvider(('enrollments', null)).future))
      if (_mine(r, uid)) r,
  ];
  if (completed.isEmpty && enrollments.isEmpty) return null;

  final credits = <String, double>{};
  for (final m in await ref.watch(localRowsProvider(('course_metadata', null)).future)) {
    final v = m['credit_val'];
    if (v is num) credits[normCourse('${m['code']}')] = v.toDouble();
  }
  final programCode = (await ref.watch(profileProvider.future))?.programCode;
  final program = programCode == null || programCode.isEmpty
      ? null
      : await ref.watch(programDetailsProvider(programCode).future);
  final required = program?['total_degree_credits'];

  return computeSemesterAnalytics(
    userId: uid,
    semesterCode: semesterCode,
    completedCourses: completed,
    enrollments: enrollments,
    creditsOf: (code) => credits[code],
    requiredCredits: required is num ? required.toDouble() : null,
    scale: await ref.watch(_gradeScaleProvider.future),
  );
});
