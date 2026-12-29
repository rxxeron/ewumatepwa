/// The advising start time a student sets, always in Bangladesh time whatever
/// the device's own time zone is.
library;

/// Now in Bangladesh, as a plain date and time without a zone.
DateTime bdtNow([DateTime? now]) => _plain((now ?? DateTime.now()).toUtc().add(const Duration(hours: 6)));

DateTime _plain(DateTime t) => DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);

/// "2027-04-12T09:30:00+06:00", the form the server keeps.
String bdtIso(DateTime t) => '${t.toIso8601String().split('.').first}+06:00';

/// A saved start time, or null when there is none or it has passed: an old one
/// must never stand in for the student's next one.
DateTime? readAdvisingStart(Object? raw, {DateTime? now}) {
  final t = DateTime.tryParse('${raw ?? ''}');
  if (t == null) return null;
  final start = bdtNow(t);
  return start.isAfter(now ?? bdtNow()) ? start : null;
}
