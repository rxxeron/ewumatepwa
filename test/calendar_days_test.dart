import 'package:flutter_test/flutter_test.dart';
import 'package:ewumate/core/utils/calendar_days.dart';

void main() {
  final days = CalendarDays.fromEvents([
    {'event_date': '2026-05-03', 'title': 'Regular Tuesday Classes', 'type': 'DaySwap'},
    {'event_date': '2026-02-02', 'title': '25th Convocation 2026 (Classes will remain suspended)', 'type': 'Academic'},
    {'event_date': '2026-05-13', 'title': 'Last Day of Classes', 'type': 'Academic'},
  ]);

  test('a swapped Sunday runs the Tuesday routine', () {
    expect(days.routineDay(DateTime(2026, 5, 3)), 'Tuesday');
    expect(days.routineDay(DateTime(2026, 5, 10)), 'Sunday');
    expect(days.isHoliday('2026-05-03'), isFalse);
  });

  test('suspended classes are a no-class day; ordinary events are not', () {
    expect(days.isHoliday('2026-02-02'), isTrue);
    expect(days.isHoliday('2026-05-13'), isFalse);
  });
}
