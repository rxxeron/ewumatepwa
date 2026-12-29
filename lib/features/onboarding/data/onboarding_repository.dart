import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/sync/scope_catalog.dart';
import '../../../core/data/sync/sync_signals.dart';
import '../../../core/repositories/academic_data_repository.dart';
import '../../../core/utils/course_utils.dart';
import '../../../core/utils/grade_helper.dart';

final onboardingRepositoryProvider = Provider<OnboardingRepository>((ref) {
  return OnboardingRepository(Supabase.instance.client, ref.watch(academicDataRepositoryProvider));
});

/// Onboarding data: reference data and the user's rows are read locally
/// (server only before the first sync); every write goes through the outbox via
/// [AcademicDataRepository], so the launch gate sees it at once and it survives
/// a dropped connection.
class OnboardingRepository {
  final SupabaseClient _client;
  final AcademicDataRepository _data;

  OnboardingRepository(this._client, this._data);

  User? get _user => _client.auth.currentUser;

  Future<List<Map<String, dynamic>>> fetchDepartments() async {
    final departments = <String, Map<String, dynamic>>{};
    for (final row in await _data.programs()) {
      final rawDept = '${row['department_name'] ?? ''}'.trim();
      if (rawDept.isEmpty) continue;
      final dept = departments.putIfAbsent(
        rawDept.toLowerCase(),
        () => {'name': rawDept, 'track': row['track'], 'programs': <Map<String, String>>[]},
      );
      (dept['programs'] as List).add({'id': '${row['program_code']}', 'title': '${row['name']}'});
    }
    return departments.values.toList();
  }

  /// Semester codes, chronological (spring < summer < fall within a year).
  static List<String> _chronological(Iterable<String> codes) {
    final list = codes.where((s) => s.isNotEmpty && !s.contains('_')).toSet().toList();
    list.sort((a, b) {
      final x = semesterOrder(a), y = semesterOrder(b);
      if (x != null && y != null) return x.compareTo(y);
      return a.compareTo(b);
    });
    return list;
  }

  /// Newest first.
  Future<List<String>> fetchSemesters() async =>
      _chronological((await _data.semesters()).map((e) => '${e['code'] ?? ''}')).reversed.toList();

  Future<void> saveProgram(
    String programId,
    String programName,
    String department,
    String admittedSemester,
    String semType,
  ) async {
    final user = _user;
    if (user == null) return;
    final programCode = programId.toUpperCase();
    final existing = await _data.profile();

    // A different program/department/admission semester starts the history over.
    if (existing != null) {
      final changed = '${existing['program_code'] ?? ''}'.toUpperCase() != programCode ||
          existing['department_name']?.toString() != department ||
          normSemester('${existing['admitted_semester'] ?? ''}') !=
              normSemester(admittedSemester);
      if (changed) await _clearAcademicHistory();
    }

    final payload = <String, dynamic>{
      'program_code': programCode,
      'program_name': programName,
      'department_name': department,
      'admitted_semester': admittedSemester,
      'onboarding_status': 'course_history',
    };
    if (existing == null) {
      final meta = user.userMetadata;
      final name = '${meta?['full_name'] ?? meta?['name'] ?? meta?['displayName'] ?? 'Student'}';
      payload['full_name'] = name;
      payload['nickname'] = name.split(' ').first;
    }
    await _data.saveProfileFields(payload, label: 'Program');
  }

  Future<void> _clearAcademicHistory() async {
    await _data.replaceCompletedCourses(const []);
    for (final e in await _data.myEnrollments()) {
      final sem = '${e['semester_code'] ?? ''}';
      if (sem.isNotEmpty) await _data.setSemesterEnrollments(sem, const []);
    }
  }

  Future<void> completeOnboarding() async {
    if (_user == null) return;
    await _data.saveProfileFields({'onboarding_status': 'completed'}, label: 'Finish onboarding');
    SyncSignals.instance.request(force: true, reason: 'onboarding completed');
  }

  Future<Map<String, dynamic>> getActiveSemesterConfig() async {
    if (_user == null) return {'track': null, 'current_semester_code': null};
    final profile = await _data.profile();
    final track = CourseUtils.normalizeTrack('${profile?['track'] ?? profile?['semester_type'] ?? ''}');
    final active = await _data.activeSemester(track);
    return {'track': track, 'current_semester_code': active?['current_semester_code']};
  }

  /// Chronological, oldest first; bi-semester tracks have no summer.
  Future<List<String>> getAllSemesters({required String semesterType}) async {
    var list = _chronological((await _data.semesters()).map((e) => '${e['code'] ?? ''}'));
    if (CourseUtils.isBiTrack(semesterType)) {
      list = list.where((s) => !s.toLowerCase().contains('summer')).toList();
    }
    return list;
  }

  Future<void> saveProfileDetails({
    required String fullName,
    required String nickname,
    required String studentId,
    String? photoUrl,
  }) async {
    if (_user == null) throw Exception('User not authenticated');
    await _data.saveProfileFields({
      'full_name': fullName,
      'nickname': nickname,
      'student_id': studentId,
      if (photoUrl != null) 'photo_url': photoUrl,
    }, label: 'Profile details');
  }

  Future<Map<String, dynamic>> fetchUserProfile() async => await _data.profile() ?? {};

  /// Server-side recalculation of stats and schedule. Runs only after the
  /// queued writes reached the server (otherwise the server's own triggers
  /// recalculate when they land).
  Future<void> recalculateStats([String? semesterCode]) async {
    final user = _user;
    if (user == null) return;
    try {
      if (!await _data.pushNow()) return;
      await Future.wait([
        _client.functions.invoke('sync-academic-stats', body: {'user_id': user.id}),
        _client.functions.invoke('sync-schedule', body: {
          'user_id': user.id,
          if (semesterCode != null) 'semester_code': normSemester(semesterCode),
        }),
      ]);
      SyncSignals.instance.request(force: true, reason: 'stats recalculated');
    } catch (e) {
      if (kDebugMode) debugPrint('[OnboardingRepo] Recalc/Sync Error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> fetchCompletedCourses() async => [
        for (final r in await _data.myCompletedCourses())
          {'course_code': r['course_code'], 'semester_code': r['semester_code'], 'grade': r['grade']},
      ];

  Future<List<Map<String, dynamic>>> fetchActiveEnrollments() async => [
        for (final r in await _data.myEnrollments())
          {
            'course_code': r['course_code'],
            'section_id': r['section_id'],
            'section': r['section'],
            'semester_code': r['semester_code'],
          },
      ];

  Future<List<Map<String, dynamic>>> fetchCourseCatalog({
    String? semester,
    bool isCurrent = false,
    String searchQuery = '',
  }) async {
    final q = searchQuery.trim().toLowerCase();
    bool hit(Object? code, Object? name) =>
        q.isEmpty || '${code ?? ''}'.toLowerCase().contains(q) || '${name ?? ''}'.toLowerCase().contains(q);

    if (isCurrent && semester != null) {
      try {
        final sections = await _data.semesterSections(semester);
        if (sections.isNotEmpty) {
          return [
            for (final e in sections)
              if (hit(e['course_code'], e['course_name']))
                {
                  'id': e['id'],
                  'code': e['course_code'],
                  'name': e['course_name'],
                  'credit_val': e['credit_val'],
                  'section': e['section_number'],
                  'faculty': e['faculty_initials'],
                  'schedule': e['schedule_data'],
                },
          ];
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[OnboardingRepo] sections of $semester unavailable, using the catalog: $e');
      }
    }
    return [
      for (final e in await _data.courseMetadata())
        if (hit(e['code'], e['name'])) {'code': e['code'], 'name': e['name'], 'credit_val': e['credit_val']},
    ];
  }

  Future<void> saveCourseHistory(
    Map<String, Map<String, String>> history,
    List<String> enrolledIds,
    String runningSemester, {
    List<Map<String, dynamic>>? enrolledCourseDetails,
  }) async {
    if (_user == null) return;
    final running = normSemester(runningSemester);

    final credits = {
      for (final m in await _data.courseMetadata())
        if (m['credit_val'] is num) '${m['code']}': (m['credit_val'] as num).toDouble(),
    };

    final completed = <Map<String, dynamic>>[];
    history.forEach((semester, courses) {
      final sem = normSemester(semester);
      if (sem == running) return;
      courses.forEach((code, grade) {
        completed.add({
          'course_code': code,
          'semester_code': sem,
          'grade': grade,
          'grade_point': GradeHelper.getGradePoint(grade, semesterCode: sem),
          'credits': credits[code] ?? 3.0,
        });
      });
    });

    // Running semester: "CSE101_Sec3" style codes carry the section.
    final seen = <String>{};
    final enrolled = <Map<String, dynamic>>[];
    for (final detail in enrolledCourseDetails ?? const <Map<String, dynamic>>[]) {
      final raw = '${detail['code']}';
      final code = raw.contains('_') ? raw.split('_')[0] : raw;
      if (!seen.add(code.toUpperCase())) continue;
      enrolled.add({
        'course_code': code,
        'section': raw.contains('_Sec') ? raw.split('_Sec')[1] : '${detail['section'] ?? ''}',
        'section_id': detail['id'],
        'course_name': detail['name'] ?? '',
      });
    }

    await _data.replaceCompletedCourses(completed, keepSemester: running);
    await _data.setSemesterEnrollments(running, enrolled);
    await recalculateStats(runningSemester);
  }
}
