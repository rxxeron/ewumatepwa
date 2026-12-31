/// The one place that normalizes semester and course codes in the app.
///
/// The rules match the server's `sync.norm_semester()` and
/// `sync.norm_course()`, so a key built here equals the one stored in synced
/// rows. Use these instead of hand-written `replaceAll(' ', '')` chains.
library;

final _separators = RegExp(r'[-_\s]');
final _yearFirst = RegExp(r'^(\d{4})([a-z]+)$');
final _term = RegExp(r'^(spring|summer|fall)(\d{4})$');
final _nameYear = RegExp(r'^([a-z]+)(\d{4})$');

/// Canonical semester key: lowercase, no spaces/dashes/underscores, name
/// before year ("Fall 2026", "FALL_2026", "2026-fall" -> "fall2026").
String normSemester(String? s) {
  final c = (s ?? '').trim().toLowerCase().replaceAll(_separators, '');
  final yearFirst = _yearFirst.firstMatch(c);
  return yearFirst == null ? c : '${yearFirst.group(2)}${yearFirst.group(1)}';
}

/// Canonical course code: uppercase, no spaces/dashes/underscores
/// ("cse 101", "CSE-101" -> "CSE101").
String normCourse(String? code) =>
    (code ?? '').trim().toUpperCase().replaceAll(_separators, '');

final _secondCode = RegExp(r'^([A-Z]+)[79](\d{3}[A-Z]?)$');
final _ownSeven = RegExp(r'^(CE|PHRM)7');

/// The catalogue's code of a course. The university gives many courses a second
/// code (ENG100 is ENG7100 on the grade sheet, ACT521 is ACT9521): both give
/// ENG100 here, so results count once. CE and PHRM 7xxx courses are courses of
/// their own. Same rule as the server's `public.catalog_course()`.
String catalogCourse(String? code) {
  final raw = (code ?? '').trim().toUpperCase();
  if (raw.startsWith('LAW')) return raw;
  final c = normCourse(raw);
  if (_ownSeven.hasMatch(c)) return c;
  return c.replaceFirstMapped(_secondCode, (m) => '${m[1]}${m[2]}');
}

/// Monotonic chronological key for a semester ("spring2026" -> 20261,
/// "summer2026" -> 20262, "fall2026" -> 20263), or null if unparseable.
int? semesterOrder(String? s) {
  final m = _term.firstMatch(normSemester(s));
  if (m == null) return null;
  final term = switch (m.group(1)) {
    'spring' => 1,
    'summer' => 2,
    'fall' => 3,
    _ => 0,
  };
  return int.parse(m.group(2)!) * 10 + term;
}

/// The semester before [s] ("spring2027" -> "fall2026"), or null if unparseable.
/// Bi-semester tracks have no summer.
String? previousSemester(String? s, {bool biSemester = false}) {
  final order = semesterOrder(s);
  if (order == null) return null;
  final year = order ~/ 10;
  return switch (order % 10) {
    1 => 'fall${year - 1}',
    2 => 'spring$year',
    _ => biSemester ? 'spring$year' : 'summer$year',
  };
}

/// Display form of a semester: "fall2026", "FALL_2026" -> "Fall 2026".
/// Anything that is not name+year comes back unchanged.
String semesterLabel(String? s) {
  final raw = s ?? '';
  final m = _nameYear.firstMatch(normSemester(raw));
  if (m == null) return raw;
  final name = m.group(1)!;
  return '${name[0].toUpperCase()}${name.substring(1)} ${m.group(2)}';
}

/// The term running on [d] by the calendar ("spring2027"): a stand-in until
/// the real current semester has loaded.
String termOn(DateTime d) => '${d.month <= 4 ? 'spring' : (d.month <= 8 ? 'summer' : 'fall')}${d.year}';

/// Whether [code] is a semester before the running one.
bool isFinishedSemester(String? code, String? running) {
  final a = semesterOrder(code), b = semesterOrder(running);
  return a != null && b != null && a < b;
}
