import 'package:intl/intl.dart';

/// One reading of the academic calendar for every screen: which dates have no
/// classes, and which dates follow another weekday's routine ("Regular Tuesday
/// Classes" held on a Sunday).
class CalendarDays {
  CalendarDays._(this.holidays, this.swaps);

  /// Dates (yyyy-MM-dd) with no regular classes.
  final Set<String> holidays;

  /// Date (yyyy-MM-dd) -> weekday whose routine runs that day.
  final Map<String, String> swaps;

  static final _swap = RegExp(
    r'regular\s+(sunday|monday|tuesday|wednesday|thursday|friday|saturday)\s+class',
    caseSensitive: false,
  );

  static CalendarDays fromEvents(Iterable<dynamic> events) {
    final holidays = <String>{};
    final swaps = <String, String>{};
    for (final ev in events) {
      if (ev is! Map) continue;
      final date = (ev['event_date'] ?? ev['date'] ?? '').toString();
      if (date.isEmpty) continue;
      final title = (ev['title'] ?? ev['name'] ?? '').toString();
      final m = _swap.firstMatch(title);
      if (m != null) {
        final d = m.group(1)!.toLowerCase();
        swaps[date] = d[0].toUpperCase() + d.substring(1);
      } else if (isHolidayEvent(ev, title)) {
        holidays.add(date);
      }
    }
    return CalendarDays._(holidays, swaps);
  }

  /// The no-class rule shared by the dashboard, reminders and attendance.
  static bool isHolidayEvent(Map<dynamic, dynamic> event, String title) {
    if (event['is_holiday'] == true || event['type']?.toString().toLowerCase() == 'holiday') return true;
    final t = title.toLowerCase();
    if (_swap.hasMatch(t)) return false;
    const words = [
      'holiday', 'vacation', 'break', 'leave', 'off day', 'day off', 'no classes',
      'university closed', 'closed', 'eid', 'puja', 'suspend',
    ];
    return words.any(t.contains);
  }

  bool isHoliday(String dateStr) => holidays.contains(dateStr);

  /// Weekday whose class routine runs on [date].
  String routineDay(DateTime date) {
    final key = DateFormat('yyyy-MM-dd').format(date);
    return swaps[key] ?? DateFormat('EEEE').format(date);
  }
}
