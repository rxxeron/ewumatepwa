import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/data_providers.dart';
import '../data/db/app_database.dart';
import '../data/repos/local_first.dart';
import '../data/repos/local_writer.dart';
import '../data/sync/outbox.dart';
import '../data/sync/scope_catalog.dart';
import '../utils/course_utils.dart';

/// The one place feature code reads synced academic tables and writes the
/// user's academic records.
///
/// Reads come from the local database once the table's scope has synced
/// ([LocalFirst]); before that (first launch, or a semester this device does
/// not keep) the same query runs on the server. Writes change the local rows
/// at once and go to the server through the outbox ([LocalWriter]), so a
/// screen never calls Supabase for these tables itself.
class AcademicDataRepository {
  final SupabaseClient _client;
  final AppDatabase _db;
  final Outbox _outbox;

  /// Runs one sync (outbox push first). Injected so tests can drive it.
  final Future<SyncPushResult> Function()? _syncNow;

  /// Signed-in user id; injected in tests.
  final String? Function()? _userId;

  AcademicDataRepository(
    this._client,
    this._db,
    this._outbox, {
    Future<SyncPushResult> Function()? syncNow,
    String? Function()? userId,
  })  : _syncNow = syncNow,
        _userId = userId;

  String? get userId => _userId?.call() ?? _client.auth.currentUser?.id;

  LocalFirst get _local => LocalFirst(_db, userId: userId);

  String _requireUser() => userId ?? (throw StateError('Not signed in'));

  LocalWriter _writer() => LocalWriter(_db, _outbox, _requireUser());

  static List<Map<String, dynamic>> _list(dynamic res) =>
      (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  /// Pages through a whole server table (PostgREST returns at most 1000 rows a call).
  Future<List<Map<String, dynamic>>> _serverAll(String table, {String order = 'id'}) async {
    final out = <Map<String, dynamic>>[];
    const page = 1000;
    for (var offset = 0; offset < 50000; offset += page) {
      final rows = _list(await _client.from(table).select().order(order).range(offset, offset + page - 1));
      out.addAll(rows);
      if (rows.length < page) break;
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Reference / meta data
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> programs() =>
      _local.rows('programs', server: () => _serverAll('programs', order: 'program_code'));

  /// Semester rows, newest first (by `created_at`).
  Future<List<Map<String, dynamic>>> semesters() => _local.rows(
        'semesters',
        server: () async => _list(await _client.from('semesters').select().order('created_at', ascending: false)),
        compare: rowOrder('created_at', ascending: false),
      );

  Future<Map<String, dynamic>?> activeSemester(String track) {
    final t = CourseUtils.normalizeTrack(track);
    return _local.row(
      'active_semester',
      where: (r) => r['track'] == t,
      server: () async => await _client.from('active_semester').select().eq('track', t).maybeSingle(),
    );
  }

  Future<List<Map<String, dynamic>>> courseMetadata() =>
      _local.rows('course_metadata', server: () => _serverAll('course_metadata', order: 'code'), compare: rowOrder('code'));

  /// Catalog row of a course (any spelling of its code).
  Future<Map<String, dynamic>?> courseMeta(String code) async {
    final all = await courseMetadata();
    return all.where((r) => CourseUtils.areEquivalent('${r['code']}', code)).firstOrNull;
  }

  /// Sections of a semester (`courses_<sem>`).
  Future<List<Map<String, dynamic>>> semesterSections(String semesterCode) {
    final sem = normSemester(semesterCode);
    return _local.rows('courses_$sem', server: () => _serverAll('courses_$sem'));
  }

  /// One section of a course in a semester, by section number.
  Future<Map<String, dynamic>?> section(String semesterCode, String courseCode, String sectionNumber) async {
    final rows = await semesterSections(semesterCode);
    return rows
        .where((r) =>
            CourseUtils.areEquivalent('${r['course_code']}', courseCode) &&
            '${r['section_number']}'.trim() == sectionNumber.trim())
        .firstOrNull;
  }

  Future<List<Map<String, dynamic>>> gradeScale() =>
      _local.rows('grade_scale', server: () async => _list(await _client.from('grade_scale').select()));

  Future<List<Map<String, dynamic>>> tutorials() => _local.rows(
        'tutorials',
        server: () async => _list(await _client.from('tutorials').select().order('display_order', ascending: true)),
        compare: rowOrder('display_order'),
      );

  Future<List<Map<String, dynamic>>> facultyMaster() => _local.rows(
        'faculty_master',
        server: () => _serverAll('faculty_master', order: 'short_name'),
        compare: rowOrder('short_name'),
      );

  // ---------------------------------------------------------------------------
  // The user's own rows
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> profile() async {
    final uid = userId;
    if (uid == null) return null;
    return _local.row(
      'profiles',
      where: (r) => r['id'] == uid,
      server: () async => await _client.from('profiles').select().eq('id', uid).maybeSingle(),
    );
  }

  Future<List<Map<String, dynamic>>> myEnrollments({String? semesterCode}) async {
    final uid = userId;
    if (uid == null) return [];
    final sem = semesterCode == null ? null : normSemester(semesterCode);
    return _local.rows(
      'enrollments',
      semester: sem,
      where: (r) => r['user_id'] == uid,
      server: () async {
        final rows = _list(await _client.from('enrollments').select().eq('user_id', uid));
        return sem == null ? rows : rows.where((r) => normSemester('${r['semester_code']}') == sem).toList();
      },
    );
  }

  Future<List<Map<String, dynamic>>> myCompletedCourses() async {
    final uid = userId;
    if (uid == null) return [];
    return _local.rows(
      'completed_courses',
      where: (r) => r['user_id'] == uid,
      server: () async => _list(await _client.from('completed_courses').select().eq('user_id', uid)),
    );
  }

  Future<List<Map<String, dynamic>>> myMarks({String? semesterCode}) async {
    final uid = userId;
    if (uid == null) return [];
    final sem = semesterCode == null ? null : normSemester(semesterCode);
    return _local.rows(
      'semester_course_marks',
      semester: sem,
      where: (r) => r['user_id'] == uid,
      server: () async {
        final rows = _list(await _client.from('semester_course_marks').select().eq('user_id', uid));
        return sem == null ? rows : rows.where((r) => normSemester('${r['semester_code']}') == sem).toList();
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Writes (local first, queued for the server)
  // ---------------------------------------------------------------------------

  /// Columns of the profile the server computes; never sent from the app.
  static const serverManagedProfileColumns = {
    'cgpa', 'total_credits_earned', 'enrolled_sections', 'enrolled_sections_next', 'enrolled_credits',
    'enrolled_credits_next', 'total_courses_completed', 'past_history', 'last_active_at', 'app_open_count',
    'updated_at', 'created_at', 'sync_xid',
  };

  /// Sets some profile columns (creates the row when the user has none yet).
  Future<void> saveProfileFields(Map<String, dynamic> values, {String label = 'Profile update'}) async {
    final uid = _requireUser();
    final row = {...values, 'id': uid}..removeWhere((k, _) => serverManagedProfileColumns.contains(k));
    await _writer().upsert('profiles', row, label: label);
  }

  /// Sets the grade of an enrollment (the server's trigger moves it to the
  /// completed courses).
  Future<void> setEnrollmentGrade(String enrollmentId, {required String grade, required double gradePoints}) async {
    final status = grade == 'W' ? 'withdrawn' : (grade == 'I' ? 'incomplete' : 'completed');
    await _writer().update(
      'enrollments',
      enrollmentId,
      {'grade': grade, 'grade_points': gradePoints, 'status': status},
      label: 'Grade $grade',
    );
  }

  /// Makes the user's completed courses equal [rows] (each with course_code,
  /// semester_code, grade, grade_point, credits). Rows of [keepSemester], and of
  /// every semester [keepWhen] accepts, are never removed.
  /// Existing rows keep their ids, so attached data is never re-created, and
  /// their course code: ENG7100 from the portal updates the student's ENG100.
  Future<void> replaceCompletedCourses(
    List<Map<String, dynamic>> rows, {
    String? keepSemester,
    bool Function(String semester)? keepWhen,
  }) async {
    final uid = _requireUser();
    final keep = keepSemester == null ? null : normSemester(keepSemester);
    String key(Map<String, dynamic> r) =>
        '${normSemester('${r['semester_code']}')}|${catalogCourse('${r['course_code']}')}';

    final existing = <String, Map<String, dynamic>>{};
    for (final r in await myCompletedCourses()) {
      existing.putIfAbsent(key(r), () => r);
    }
    final incoming = {for (final r in rows) key(r): r};
    final w = _writer();

    for (final e in (await myCompletedCourses())) {
      final sem = normSemester('${e['semester_code']}');
      if (keep != null && sem == keep) continue;
      final k = key(e);
      if (!incoming.containsKey(k) && (keepWhen?.call(sem) ?? false)) continue;
      // Remove rows no longer in the history, and duplicates of a kept row.
      if (!incoming.containsKey(k) || existing[k]?['id'] != e['id']) {
        await w.delete('completed_courses', '${e['id']}', label: 'Remove ${e['course_code']}');
      }
    }
    for (final entry in incoming.entries) {
      final r = entry.value;
      await w.upsert(
        'completed_courses',
        {
          ...r,
          'id': existing[entry.key]?['id'] ?? const Uuid().v4(),
          // The row keeps the code the student knows it by, not the sheet's second code.
          if (existing[entry.key] case final e? when normCourse('${e['course_code']}') != normCourse('${r['course_code']}'))
            'course_code': e['course_code'],
          'user_id': uid,
          'semester_code': normSemester('${r['semester_code']}'),
        },
        label: 'Course history ${r['course_code']}',
      );
    }
  }

  /// Makes the user's enrollments of [semesterCode] equal [courses] (each with
  /// course_code, section, optional section_id and course_name), keeping the id
  /// (and so the marks and attendance) of every course that stays. A marks row
  /// is created for each course that has none.
  Future<void> setSemesterEnrollments(String semesterCode, List<Map<String, dynamic>> courses) async {
    final uid = _requireUser();
    final sem = normSemester(semesterCode);
    final w = _writer();
    final current = await myEnrollments(semesterCode: sem);
    final marks = await myMarks(semesterCode: sem);

    Map<String, dynamic>? find(List<Map<String, dynamic>> rows, String code) =>
        rows.where((r) => CourseUtils.areEquivalent('${r['course_code']}', code)).firstOrNull;

    for (final e in current) {
      if (find(courses, '${e['course_code']}') == null) {
        await w.delete('enrollments', '${e['id']}', label: 'Drop ${e['course_code']}');
      }
    }

    for (final c in courses) {
      final code = '${c['course_code']}';
      final existing = find(current, code);
      final section = '${c['section'] ?? existing?['section'] ?? ''}';
      final sectionId = c['section_id'] ?? existing?['section_id'];
      final changed = existing == null ||
          '${existing['section'] ?? ''}'.trim() != section.trim() ||
          (sectionId != null && existing['section_id'] != sectionId);
      if (changed) {
        await w.upsert(
          'enrollments',
          {
            'id': existing?['id'] ?? const Uuid().v4(),
            'user_id': uid,
            'course_code': existing?['course_code'] ?? code,
            'semester_code': sem,
            'section': section,
            if (sectionId != null) 'section_id': sectionId,
            'status': 'enrolled',
          },
          label: 'Enroll in $code',
        );
      }

      final mark = find(marks, code);
      if (mark == null || '${mark['section'] ?? ''}'.trim() != section.trim()) {
        await w.upsert(
          'semester_course_marks',
          {
            'id': mark?['id'] ?? const Uuid().v4(),
            'user_id': uid,
            'course_code': mark?['course_code'] ?? code,
            'semester_code': sem,
            'section': section,
            if (mark == null) 'course_name': c['course_name'] ?? '',
          },
          label: 'Marks for $code',
        );
      }
    }
  }

  /// Pushes queued writes now and pulls what the server derived from them.
  /// True when every queued write reached the server; false when some are still
  /// queued (offline: they upload with the next sync, nothing is lost). Throws
  /// when the server rejected a write (its local change has been rolled back).
  Future<bool> pushNow() async {
    final run = _syncNow;
    if (run == null) return false;
    final r = await run();
    if (r.rejected > 0) throw Exception('The server did not accept some of the changes. Please try again.');
    return !r.offline && await _outbox.pendingCount() == 0;
  }
}

class SyncPushResult {
  final bool offline;
  final int rejected;
  const SyncPushResult({required this.offline, required this.rejected});
}

final academicDataRepositoryProvider = Provider<AcademicDataRepository>((ref) {
  return AcademicDataRepository(
    Supabase.instance.client,
    ref.watch(appDatabaseProvider),
    ref.watch(outboxProvider),
    syncNow: () async {
      final c = ref.read(syncCoordinatorProvider);
      if (c == null) throw StateError('Not signed in');
      final r = await c.syncNow(force: true);
      return SyncPushResult(offline: r.offline, rejected: r.outboxRejected);
    },
  );
});
