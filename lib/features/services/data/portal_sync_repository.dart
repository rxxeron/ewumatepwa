import 'package:ewumate/core/utils/normalize.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/repos/local_writer.dart';
import '../../../core/repositories/academic_data_repository.dart';
import '../../../core/services/portal_service.dart';
import '../../../core/utils/course_utils.dart';

final portalSyncRepositoryProvider = Provider<PortalSyncRepository>((ref) {
  return PortalSyncRepository(ref.watch(academicDataRepositoryProvider), () => ref.read(localWriterProvider));
});

/// Applies a portal import to the user's records. Everything is written to the
/// local database at once and queued for the server (outbox), with ids of rows
/// that stay kept, so marks, attendance and exceptions survive a re-import.
class PortalSyncRepository {
  final AcademicDataRepository _data;
  final LocalWriter? Function() _writer;

  PortalSyncRepository(this._data, this._writer);

  /// Course code -> title, from the semester's sections, else the catalog.
  Future<Map<String, String>> fetchCourseNames(String activeSemCode) async {
    final names = <String, String>{};
    void add(Object? code, Object? name) {
      final c = '${code ?? ''}', n = '${name ?? ''}';
      if (c.isNotEmpty && n.isNotEmpty) names.putIfAbsent(c, () => n);
    }

    try {
      for (final r in await _data.semesterSections(activeSemCode)) {
        add(r['course_code'], r['course_name']);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PortalSyncRepo] sections of $activeSemCode unavailable: $e');
    }
    if (names.isEmpty) {
      try {
        for (final r in await _data.courseMetadata()) {
          add(r['code'], r['name']);
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[PortalSyncRepo] catalog unavailable: $e');
      }
    }
    return names;
  }

  static String _cleanCode(String code) =>
      (code.contains(' ') ? code.split(' ')[0] : code).toUpperCase().replaceAll(' ', '');

  /// Makes the semester's enrollments match the portal (keeping existing rows'
  /// ids) and stores the portal's weekly grid for courses the section list lacks.
  Future<void> syncActiveSchedule({
    required String userId,
    required String activeSemCode,
    required List<PortalEnrolledCourse> activeCourses,
    required Map<String, String> courseNames,
    required Map<String, dynamic> weeklyGrid,
  }) async {
    final byCode = <String, PortalEnrolledCourse>{};
    for (final c in activeCourses) {
      byCode[_cleanCode(c.courseCode)] = c;
    }
    final sections = await _data.semesterSections(activeSemCode).catchError((_) => <Map<String, dynamic>>[]);

    await _data.setSemesterEnrollments(activeSemCode, [
      for (final e in byCode.entries)
        {
          'course_code': e.key,
          'section': e.value.section,
          'section_id': sections
              .where((s) =>
                  CourseUtils.areEquivalent('${s['course_code']}', e.key) &&
                  '${s['section_number']}'.trim() == e.value.section.trim())
              .firstOrNull?['id'],
          'course_name': courseNames[e.key] ?? e.key,
        },
    ]);

    final writer = _writer();
    if (writer != null) {
      await writer.upsert(
        'user_semester_states',
        {
          'user_id': userId,
          'semester_code': normSemester(activeSemCode),
          'weekly_grid_cache': weeklyGrid,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        pk: const ['user_id', 'semester_code'],
        onConflict: 'user_id,semester_code',
        label: 'Weekly schedule',
      );
    }
  }

  /// Brings the completed courses in line with the portal's grade sheet.
  ///
  /// The sheet lists only published grades, so a missing course is removed only
  /// from semesters older than the newest one on the sheet. Grades of a semester
  /// the sheet does not have (or not completely) yet stay as the student saved them.
  Future<void> syncAcademicHistory({
    required String userId,
    required List<Map<String, dynamic>> parsedGrades,
  }) async {
    if (parsedGrades.isEmpty) return;
    final onSheet = {for (final c in parsedGrades) normSemester('${c['semester_code'] ?? ''}')};
    final newest = onSheet.map((s) => semesterOrder(s) ?? 0).reduce((a, b) => a > b ? a : b);
    await _data.replaceCompletedCourses([
      for (final c in parsedGrades)
        {
          'course_code': c['course_code'],
          'grade': c['grade'],
          'grade_point': c['grade_point'],
          'credits': c['credits'],
          'semester_code': normSemester('${c['semester_code'] ?? ''}'),
        },
    ], keepWhen: (s) => !onSheet.contains(s) || (semesterOrder(s) ?? 0) >= newest);
  }

  /// Matches the portal's program to one of ours and saves the profile.
  Future<void> syncProfileMetadata({
    required String userId,
    required PortalStudentProfile profile,
  }) async {
    var code = profile.programCode.trim();
    var name = profile.programName.trim();
    var dept = profile.departmentName.trim();

    try {
      final match = matchProgram(await _data.programs(), code: code, name: name);
      if (match != null) {
        code = '${match['program_code'] ?? code}';
        name = '${match['name'] ?? name}';
        dept = '${match['department_name'] ?? dept}';
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[PortalSyncRepo] Program matching note: $e');
    }

    final admitted = normSemester(profile.admittedSemester);
    await _data.saveProfileFields({
      'student_id': profile.studentId,
      'program_code': code.toUpperCase(),
      'program_name': name,
      'department_name': dept,
      'onboarding_status': 'completed',
      if (profile.fullName.isNotEmpty) 'full_name': profile.fullName,
      if (admitted.isNotEmpty) 'admitted_semester': admitted,
    }, label: 'Portal profile');
  }

  /// Exact code, then name containment either way, then code containment.
  @visibleForTesting
  static Map<String, dynamic>? matchProgram(List<Map<String, dynamic>> programs,
      {required String code, required String name}) {
    final c = code.toUpperCase();
    final n = name.toLowerCase();
    String pc(Map<String, dynamic> p) => '${p['program_code'] ?? ''}'.toUpperCase();
    return programs.where((p) => pc(p) == c).firstOrNull ??
        (n.isEmpty
            ? null
            : programs.where((p) {
                final pn = '${p['name'] ?? ''}'.toLowerCase();
                return pn.isNotEmpty && (pn.contains(n) || n.contains(pn));
              }).firstOrNull) ??
        (c.isEmpty ? null : programs.where((p) => pc(p).contains(c)).firstOrNull);
  }

  Future<void> markOnboardingCompleted(String userId) =>
      _data.saveProfileFields({'onboarding_status': 'completed'}, label: 'Finish onboarding');
}
