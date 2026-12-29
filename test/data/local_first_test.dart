import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/repos/local_first.dart';
import 'package:ewumate/core/data/sync/scope_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> markSynced(String scope) => db
      .into(db.syncScopes)
      .insert(SyncScopesCompanion.insert(scope: scope, cursor: const Value('c1')));

  Future<void> put(String tbl, String id, String scope, Map<String, dynamic> data, {String? semester}) =>
      db.putRow(tbl: tbl, rowId: id, scope: scope, semester: semester, data: data);

  group('ScopeCatalog.scopeOf', () {
    test('maps synced tables to their scope', () {
      expect(ScopeCatalog.scopeOf('enrollments', userId: 'u1'), 'user:u1');
      expect(ScopeCatalog.scopeOf('enrollments'), isNull);
      expect(ScopeCatalog.scopeOf('my_faculty_reviews', userId: 'u1'), 'user:u1');
      expect(ScopeCatalog.scopeOf('faculty_reviews'), 'reviews');
      expect(ScopeCatalog.scopeOf('semesters'), 'meta');
      expect(ScopeCatalog.scopeOf('course_metadata'), 'reference');
      expect(ScopeCatalog.scopeOf('faculty_master'), 'faculty');
      expect(ScopeCatalog.scopeOf('courses_fall2026'), 'courses:fall2026');
      expect(ScopeCatalog.scopeOf('calendar_fall2026_phrm_llb'), 'calendar:fall2026');
      expect(ScopeCatalog.scopeOf('study_materials'), isNull);
    });
  });

  group('LocalFirst', () {
    test('reads the server while the scope has not synced', () async {
      await put('semesters', 'fall2026', 'meta', {'code': 'fall2026'});
      final rows = await LocalFirst(db).rows('semesters', server: () async => [
            {'code': 'server'},
          ]);
      expect(rows.single['code'], 'server');
    });

    test('reads locally once synced: filter, order and limit', () async {
      await markSynced('meta');
      await put('semesters', 'a', 'meta', {'code': 'spring2026', 'created_at': '2026-01-01'});
      await put('semesters', 'b', 'meta', {'code': 'fall2026', 'created_at': '2026-08-01'});
      await put('semesters', 'c', 'meta', {'code': 'summer2026', 'created_at': null});
      var called = false;
      final rows = await LocalFirst(db).rows(
        'semesters',
        where: (r) => r['code'] != 'spring2026',
        compare: rowOrder('created_at', ascending: false),
        limit: 5,
        server: () async {
          called = true;
          return [];
        },
      );
      expect(called, isFalse);
      // Postgres DESC puts nulls first.
      expect(rows.map((r) => r['code']), ['summer2026', 'fall2026']);
    });

    test('falls back to local rows when the server read fails', () async {
      await put('enrollments', 'e1', 'user:u1', {'user_id': 'u1', 'course_code': 'CSE101'});
      final rows = await LocalFirst(db, userId: 'u1').rows(
        'enrollments',
        where: (r) => r['user_id'] == 'u1',
        server: () async => throw Exception('offline'),
      );
      expect(rows.single['course_code'], 'CSE101');
    });

    test('rethrows when the server fails and nothing is stored', () async {
      expect(
        LocalFirst(db, userId: 'u1').rows('enrollments', server: () async => throw Exception('offline')),
        throwsException,
      );
    });

    test('row: server before the scope syncs (even with a local hit), local after', () async {
      await put('course_metadata', 'CSE101', 'reference', {'code': 'CSE101', 'name': 'Local'});
      final lf = LocalFirst(db);
      expect((await lf.row('course_metadata', where: (r) => r['code'] == 'CSE101', server: () async => {'name': 'Server'}))?['name'],
          'Server');
      // Server down before the first sync: the stored row is used.
      expect((await lf.row('course_metadata', where: (r) => r['code'] == 'CSE101', server: () async => throw Exception('offline')))?['name'],
          'Local');
      await markSynced('reference');
      expect((await lf.row('course_metadata', where: (r) => r['code'] == 'CSE101', server: () async => {'name': 'Server'}))?['name'],
          'Local');
      expect(await lf.row('course_metadata', where: (r) => r['code'] == 'X', server: () async => {'name': 'S'}), isNull);
    });

    test('rowOrder compares numbers numerically', () {
      final rows = [
        {'n': 10},
        {'n': 9},
        {'n': null},
      ]..sort(rowOrder('n'));
      expect(rows.map((r) => r['n']), [9, 10, null]);
    });
  });
}
