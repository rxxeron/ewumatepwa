import 'package:ewumate/features/dashboard/dashboard_logic.dart';
import 'package:ewumate/features/schedule/presentation/widgets/class_session_tile.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduleItem _class(String start, String end) => ScheduleItem(
      id: '1',
      courseCode: 'CSE101',
      courseName: 'Intro',
      sessionType: 'Theory',
      day: 'S',
      startTime: start,
      endTime: end,
      room: '101',
      faculty: 'ABC',
    );

void main() {
  final item = _class('10:10 AM', '11:40 AM');
  DateTime at(int h, int m) => DateTime(2026, 12, 7, h, m);

  test('before the class: minutes until it starts', () {
    final cd = ClassCountdown.of(item, now: at(9, 50));
    expect((cd.number, cd.isOngoing, cd.isOver), ('20', false, false));
    expect(cd.unit, contains('starts in'));
  });

  test('more than an hour before: hours and minutes', () {
    expect(ClassCountdown.of(item, now: at(8, 0)).number, '2h 10m');
  });

  test('during the class: minutes remaining', () {
    final cd = ClassCountdown.of(item, now: at(11, 0));
    expect((cd.number, cd.isOngoing), ('40', true));
  });

  test('after the class: over', () {
    final cd = ClassCountdown.of(item, now: at(12, 0));
    expect(cd.isOver, isTrue);
  });

  test('a class tomorrow counts down to that day', () {
    final cd = ClassCountdown.of(item, now: at(20, 0), isToday: false, targetDate: DateTime(2026, 12, 8));
    expect(cd.number, '14h');
  });
}
