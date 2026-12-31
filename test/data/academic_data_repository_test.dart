import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/sync/outbox.dart';
import 'package:ewumate/core/repositories/academic_data_repository.dart';
import 'package:ewumate/features/services/data/portal_sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late AppDatabase db;
  late Outbox outbox;
  late AcademicDataRepository repo;
  const uid = 'u1';

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    outbox = Outbox(db);
    // The user scope has synced, so every read is local and nothing reaches this client.
    await db.into(db.syncScopes).insert(SyncScopesCompanion.insert(scope: 'user:$uid', cursor: const Value('c1')));
    repo = AcademicDataRepository(
      SupabaseClient('http://localhost', 'anon'),
      db,
      outbox,
      userId: () => uid,
      syncNow: () async => const SyncPushResult(offline: true, rejected: 0),
    );
  });
  tearDown(() => db.close());

  Future<void> put(String tbl, Map<String, dynamic> row) =>
      db.putRow(tbl: tbl, rowId: '${row['id']}', scope: 'user:$uid', semester: row['semester_code'] as String?, data: row);

  Future<List<Map<String, dynamic>>> queued() async => [
        for (final e in await db.select(db.outboxEntries).get())
          {'kind': e.kind, ...(jsonDecode(e.payload) as Map<String, dynamic>)},
      ];

  group('replaceCompletedCourses', () {
    test('keeps ids of courses that stay, removes the rest, adds new ones', () async {
      await put('completed_courses', {'id': 'c1', 'user_id': uid, 'course_code': 'CSE101', 'semester_code': 'fall2025', 'grade': 'A'});
      await put('completed_courses', {'id': 'c2', 'user_id': uid, 'course_code': 'MAT101', 'semester_code': 'fall2025', 'grade': 'B'});
      await put('completed_courses', {'id': 'c3', 'user_id': uid, 'course_code': 'ENG101', 'semester_code': 'spring2026', 'grade': 'B'});

      await repo.replaceCompletedCourses([
        {'course_code': 'CSE 101', 'semester_code': 'Fall 2025', 'grade': 'A-', 'grade_point': 3.7, 'credits': 3.0},
        {'course_code': 'PHY101', 'semester_code': 'fall2025', 'grade': 'B+', 'grade_point': 3.3, 'credits': 3.0},
      ], keepSemester: 'spring2026');

      final rows = await repo.myCompletedCourses();
      final byCode = {for (final r in rows) '${r['course_code']}': r};
      expect(byCode.keys, unorderedEquals(['CSE 101', 'PHY101', 'ENG101']));
      expect(byCode['CSE 101']!['id'], 'c1', reason: 'same course keeps its row');
      expect(byCode['CSE 101']!['grade'], 'A-');
      expect(byCode['ENG101']!['id'], 'c3', reason: 'the kept semester is untouched');

      final ops = await queued();
      expect(ops.where((o) => o['kind'] == 'delete').map((o) => (o['match'] as Map)['id']), ['c2']);
      expect(ops.where((o) => o['kind'] == 'upsert'), hasLength(2));
    });

    test('the portal\'s ENG7100 updates the student\'s ENG100, and a double is cleaned up', () async {
      await put('completed_courses', {'id': 'c1', 'user_id': uid, 'course_code': 'ENG100', 'semester_code': 'fall2026', 'grade': 'A+'});
      await put('completed_courses', {'id': 'c2', 'user_id': uid, 'course_code': 'MAT110', 'semester_code': 'fall2026', 'grade': 'B'});
      await put('completed_courses', {'id': 'c3', 'user_id': uid, 'course_code': 'MAT7110', 'semester_code': 'fall2026', 'grade': 'B'});

      await repo.replaceCompletedCourses([
        {'course_code': 'ENG7100', 'semester_code': 'fall2026', 'grade': 'A-', 'grade_point': 3.5, 'credits': 3.0},
        {'course_code': 'MAT7110', 'semester_code': 'fall2026', 'grade': 'B', 'grade_point': 3.0, 'credits': 3.0},
      ], keepWhen: (_) => true);

      final rows = await repo.myCompletedCourses();
      expect(rows, hasLength(2));
      final eng = rows.firstWhere((r) => r['id'] == 'c1');
      expect((eng['course_code'], eng['grade']), ('ENG100', 'A-'));
    });
  });

  group('setSemesterEnrollments', () {
    test('drops removed courses, keeps ids, adds marks rows only where missing', () async {
      await put('enrollments', {'id': 'e1', 'user_id': uid, 'course_code': 'CSE101', 'semester_code': 'fall2026', 'section': '1'});
      await put('enrollments', {'id': 'e2', 'user_id': uid, 'course_code': 'MAT101', 'semester_code': 'fall2026', 'section': '2'});
      await put('semester_course_marks', {'id': 'm1', 'user_id': uid, 'course_code': 'CSE101', 'semester_code': 'fall2026', 'section': '1'});

      await repo.setSemesterEnrollments('Fall 2026', [
        {'course_code': 'CSE101', 'section': '3', 'course_name': 'Intro'},
        {'course_code': 'ENG101', 'section': '1', 'course_name': 'English'},
      ]);

      final enrolled = await repo.myEnrollments(semesterCode: 'fall2026');
      final byCode = {for (final r in enrolled) '${r['course_code']}': r};
      expect(byCode.keys, unorderedEquals(['CSE101', 'ENG101']));
      expect(byCode['CSE101']!['id'], 'e1');
      expect(byCode['CSE101']!['section'], '3');

      final marks = await repo.myMarks(semesterCode: 'fall2026');
      final mByCode = {for (final r in marks) '${r['course_code']}': r};
      expect(mByCode['CSE101']!['id'], 'm1', reason: 'existing marks (and attendance) keep their row');
      expect(mByCode['CSE101']!['section'], '3');
      expect(mByCode['ENG101']!['course_name'], 'English');
      expect((await queued()).where((o) => o['kind'] == 'delete').map((o) => (o['match'] as Map)['id']), ['e2']);
    });

    test('an unchanged course queues nothing', () async {
      await put('enrollments', {'id': 'e1', 'user_id': uid, 'course_code': 'CSE101', 'semester_code': 'fall2026', 'section': '1'});
      await put('semester_course_marks', {'id': 'm1', 'user_id': uid, 'course_code': 'CSE101', 'semester_code': 'fall2026', 'section': '1'});
      await repo.setSemesterEnrollments('fall2026', [
        {'course_code': 'CSE101', 'section': '1'},
      ]);
      expect(await queued(), isEmpty);
    });
  });

  test('saveProfileFields never sends server-managed columns', () async {
    await put('profiles', {'id': uid, 'full_name': 'A'});
    await repo.saveProfileFields({'full_name': 'B', 'cgpa': 4.0, 'last_active_at': 'x'});
    final row = (await queued()).single['row'] as Map;
    expect(row.keys, unorderedEquals(['id', 'full_name']));
    expect((await db.getRow('profiles', uid))!['full_name'], 'B');
  });

  test('pushNow is false while writes are still queued (offline)', () async {
    await repo.saveProfileFields({'full_name': 'B'});
    expect(await repo.pushNow(), isFalse);
  });

  group('PortalSyncRepository.matchProgram', () {
    final programs = [
      {'program_code': 'CSE', 'name': 'Computer Science and Engineering', 'department_name': 'CSE'},
      {'program_code': 'BBA', 'name': 'Business Administration', 'department_name': 'BA'},
    ];
    test('exact code, then name, then code containment', () {
      expect(PortalSyncRepository.matchProgram(programs, code: 'cse', name: '')!['program_code'], 'CSE');
      expect(PortalSyncRepository.matchProgram(programs, code: 'X', name: 'business administration')!['program_code'], 'BBA');
      expect(PortalSyncRepository.matchProgram(programs, code: 'BB', name: '')!['program_code'], 'BBA');
      expect(PortalSyncRepository.matchProgram(programs, code: 'ZZZ', name: ''), isNull);
    });
  });
}
