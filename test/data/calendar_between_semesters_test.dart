import 'package:drift/native.dart';
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/repos/local_queries.dart';
import 'package:ewumate/core/data/sync/outbox.dart';
import 'package:ewumate/core/data/sync/sync_engine.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_sync_server.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> put(String table, String date, String title) => db.putRow(
      tbl: table, rowId: '$date$title', scope: 'calendar:x', semester: null, data: {'id': '$date$title', 'event_date': date, 'title': title});
  Future<List<String>> titles(String table) async =>
      [for (final e in await LocalQueries(db).calendarEvents(table, from: '2026-12-29', to: '2027-01-12')) '${e['title']}'];

  test('the break before the new semester comes from the last calendar, without repeats', () async {
    await put('calendar_fall2026', '2026-12-29', 'Semester Break');
    await put('calendar_fall2026', '2027-01-05', 'University Reopens for Spring 2027');
    expect(await titles('calendar_spring2027'), ['Semester Break', 'University Reopens for Spring 2027'],
        reason: 'all there is until the new calendar is published');

    await put('calendar_spring2027', '2027-01-05', 'University Reopens');
    await put('calendar_spring2027', '2027-01-10', 'First Day of Classes');
    expect(await titles('calendar_spring2027'), unorderedEquals(['Semester Break', 'University Reopens', 'First Day of Classes']));
  });

  test('each track looks back in its own calendar', () async {
    await put('calendar_fall2026', '2026-12-29', 'Tri break');
    await put('calendar_fall2026_phrm_llb', '2026-12-29', 'Bi break');
    expect(await titles('calendar_spring2027_phrm_llb'), ['Bi break']);
    expect(previousSemester('Fall 2027'), 'summer2027');
    expect(previousSemester('fall2027', biSemester: true), 'spring2027');
    expect(previousSemester('spring2027', biSemester: true), 'fall2026');
    expect(previousSemester('nonsense'), isNull);
  });

  group('sync', () {
    const uid = 'u1';
    late FakeSyncServer server;
    SyncEngine engine({bool real = false}) => SyncEngine(
        db: db, api: server, outbox: Outbox(db), executor: FakeExecutor(server, 'user:$uid'), userId: uid,
        pickSemesters: real ? null : (_, __) async => {'spring2027'});
    setUp(() => server = FakeSyncServer());

    test('a calendar created later arrives although the server gave it no version', () async {
      final e = engine();
      await e.sync();
      expect(await db.getRows('calendar_spring2027'), isEmpty);
      server.write('calendar:spring2027', 'calendar_spring2027', 'd1', {'id': 'd1', 'event_date': '2027-01-10', 'title': 'First Day'});
      server.versions.remove('calendar:spring2027');
      await e.sync();
      expect(await db.getRows('calendar_spring2027'), hasLength(1));
      final pulls = server.pulls;
      await e.sync();
      expect(server.pulls, pulls, reason: 'once read, it is not downloaded again');
      await e.dispose();
    });

    test("the last semester's calendar is kept, but not its course list", () async {
      server.write('meta', 'active_semester', 'tri_semester',
          {'track': 'tri_semester', 'current_semester_code': 'spring2027', 'next_semester_code': 'summer2027'});
      server.write('user:$uid', 'profiles', uid, {'id': uid, 'track': 'tri_semester'});
      server.write('calendar:fall2026', 'calendar_fall2026', 'd1', {'id': 'd1', 'event_date': '2026-12-29', 'title': 'Break'});
      server.write('courses:fall2026', 'courses_fall2026', 'c1', {'id': 'c1', 'course_code': 'CSE101'});
      final e = engine(real: true);
      await e.sync();
      expect(await db.getRows('calendar_fall2026'), hasLength(1));
      expect(await db.getRows('courses_fall2026'), isEmpty);
      await e.dispose();
    });
  });
}
