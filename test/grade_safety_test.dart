import 'package:drift/native.dart';
import 'package:drift/drift.dart' show Value;
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/sync/outbox.dart';
import 'package:ewumate/core/repositories/academic_data_repository.dart';
import 'package:ewumate/core/utils/formatters.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'package:ewumate/features/attendance/portal_attendance.dart';
import 'package:ewumate/features/auth/auth_providers.dart';
import 'package:ewumate/features/services/data/portal_sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const uid = 'u1';

Map<String, dynamic> enr(String code, String sem, String status, {String? grade}) =>
    {'id': '$code-$sem', 'user_id': uid, 'course_code': code, 'semester_code': sem, 'status': status, 'grade': grade};

void main() {
  group('who is asked for grades', () {
    final now = DateTime(2026, 12, 29);
    List<String> ask(List<Map<String, dynamic>> e,
            {String track = 'tri_semester', String current = 'spring2027', List<Map<String, dynamic>> done = const []}) =>
        [
          for (final r in enrollmentsNeedingGrades(
            track: track,
            active: {'track': track, 'current_semester_code': current},
            enrollments: e,
            completedCourses: done,
            now: now,
          ))
            '${r['course_code']}',
        ];

    test('courses the semester switch marked completed without a grade', () {
      expect(ask([enr('CSE101', 'fall2026', 'completed')]), ['CSE101']);
      expect(ask([enr('CSE101', 'fall2026', 'enrolled')]), ['CSE101']);
    });

    test('older completed courses, this semester, next semester and withdrawn ones are left alone', () {
      expect(
        ask([
          enr('A', 'summer2026', 'completed'),
          enr('B', 'spring2027', 'enrolled'),
          enr('C', 'summer2027', 'upcoming'),
          enr('D', 'fall2026', 'withdrawn'),
          enr('E', 'fall2026', 'completed', grade: 'A'),
        ]),
        isEmpty,
      );
    });

    test('a course that already has its grade is not asked again', () {
      final done = [
        {'course_code': 'CSE 101', 'semester_code': 'Fall 2026', 'grade': 'A'},
      ];
      expect(ask([enr('CSE101', 'fall2026', 'completed'), enr('CSE101', 'fall2026', 'enrolled')], done: done), isEmpty);
      expect(ask([enr('MAT101', 'fall2026', 'completed')], done: done), ['MAT101']);
    });

    test('a grade saved under the other code of the course counts too', () {
      final open = enrollmentsNeedingGrades(
        track: 'tri_semester',
        active: {'track': 'tri_semester', 'current_semester_code': 'spring2027'},
        enrollments: [{'course_code': 'ENG100', 'semester_code': 'fall2026', 'status': 'enrolled'}],
        completedCourses: [{'course_code': 'ENG7100', 'semester_code': 'fall2026', 'grade': 'A'}],
        now: DateTime(2026, 12, 31),
      );
      expect(open, isEmpty);
    });

    test('the semester before follows the track', () {
      expect(ask([enr('X', 'spring2026', 'completed')], track: 'bi_semester', current: 'fall2026'), ['X']);
      expect(ask([enr('X', 'spring2026', 'completed')], current: 'fall2026'), isEmpty);
      expect(ask([enr('X', 'summer2026', 'completed')], current: 'fall2026'), ['X']);
    });
  });

  group('portal sync', () {
    late AppDatabase db;
    late AcademicDataRepository data;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      await db.into(db.syncScopes).insert(SyncScopesCompanion.insert(scope: 'user:$uid', cursor: const Value('c1')));
      data = AcademicDataRepository(SupabaseClient('http://localhost', 'anon'), db, Outbox(db),
          userId: () => uid, syncNow: () async => const SyncPushResult(offline: true, rejected: 0));
      for (final (code, sem) in [('OLD1', 'spring2026'), ('CSE101', 'spring2026'), ('MAT1', 'summer2026'), ('ICE217', 'fall2026')]) {
        await db.putRow(
            tbl: 'completed_courses',
            rowId: '$code$sem',
            scope: 'user:$uid',
            semester: sem,
            data: {'id': '$code$sem', 'user_id': uid, 'course_code': code, 'semester_code': sem, 'grade': 'B'});
      }
    });
    tearDown(() => db.close());

    Future<Map<String, String>> sync(List<(String, String, String)> sheet) async {
      await PortalSyncRepository(data, () => null).syncAcademicHistory(userId: uid, parsedGrades: [
        for (final (c, s, g) in sheet)
          {'course_code': c, 'semester_code': s, 'grade': g, 'grade_point': 3.0, 'credits': 3.0},
      ]);
      return {for (final r in await data.myCompletedCourses()) '${r['course_code']}': '${r['grade']}'};
    }

    test('grades the portal has not published yet are kept; old mistakes are still removed', () async {
      final after = await sync([('CSE101', 'spring2026', 'A'), ('MAT1', 'summer2026', 'A-')]);
      expect(after, {'CSE101': 'A', 'MAT1': 'A-', 'ICE217': 'B'});
    });

    test('a half-published semester keeps the courses still missing', () async {
      final after = await sync([('CSE101', 'spring2026', 'A'), ('MAT1', 'summer2026', 'A'), ('MAT205', 'fall2026', 'A')]);
      expect(after, {'CSE101': 'A', 'MAT1': 'A', 'MAT205': 'A', 'ICE217': 'B'});
    });
  });

  test('student ID must be complete', () {
    expect(studentIdError('2025-2-50-123'), isNull);
    for (final bad in [null, '', '2025-2-50-12', '2025.2.50.123', '2025-2-50', 'tester1']) {
      expect(studentIdError(bad), isNotNull, reason: '$bad');
    }
  });

  test('the stand-in semester follows the calendar', () {
    expect([for (final m in [1, 4, 5, 8, 9, 12]) termOn(DateTime(2027, m))],
        ['spring2027', 'spring2027', 'summer2027', 'summer2027', 'fall2027', 'fall2027']);
  });

  test('the portal password is never written to the browser', () async {
    SharedPreferences.setMockInitialValues({});
    await PortalPasswordStore.write('pw');
    expect(await PortalPasswordStore.read(), 'pw');
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await PortalPasswordStore.clear();
    expect(await PortalPasswordStore.read(), isNull);
  });
}
