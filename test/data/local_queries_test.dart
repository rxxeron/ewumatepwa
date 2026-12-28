import 'package:drift/native.dart';
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/repos/local_queries.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> enrol(String user, String status) => db.putRow(
      tbl: 'enrollments',
      rowId: '$user-$status',
      scope: 'user:$user',
      semester: 'spring2027',
      data: {'id': '$user-$status', 'user_id': user, 'semester_code': 'spring2027', 'status': status});

  test('isEnrolled counts only the user\'s own courses that are not dropped', () async {
    final local = LocalQueries(db);
    await enrol('someone else', 'enrolled');
    await enrol('u1', 'dropped');
    expect(await local.isEnrolled('u1', 'Spring 2027'), isFalse);
    await enrol('u1', 'enrolled');
    expect(await local.isEnrolled('u1', 'Spring 2027'), isTrue);
    expect(await local.isEnrolled('u1', 'fall2026'), isFalse);
  });
}
