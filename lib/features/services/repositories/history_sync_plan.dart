import '../../../core/data/sync/scope_catalog.dart';

/// What Portal Sync changes in `completed_courses`: [save] first, and only when
/// that worked, remove [removeIds].
typedef HistorySyncPlan = ({List<Map<String, dynamic>> save, List<Object> removeIds});

/// Brings a student's finished courses in line with the portal's grade sheet.
///
/// The sheet lists only published grades, so a course missing from it is removed
/// only from semesters older than the newest one on the sheet. Grades of a
/// semester the sheet does not have (or not completely) yet stay as they are.
HistorySyncPlan planHistorySync({
  required String userId,
  required List<Map<String, dynamic>> existing,
  required List<Map<String, dynamic>> sheet,
}) {
  String key(Map<String, dynamic> r) =>
      '${normSemester('${r['semester_code'] ?? ''}')}|${normCourse('${r['course_code'] ?? ''}')}';

  final incoming = {
    for (final c in sheet)
      if (normCourse('${c['course_code'] ?? ''}').isNotEmpty) key(c): c,
  };
  if (incoming.isEmpty) return (save: const [], removeIds: const []);

  final onSheet = {for (final c in incoming.values) normSemester('${c['semester_code'] ?? ''}')};
  final newest = onSheet.map((s) => semesterOrder(s) ?? 0).reduce((a, b) => a > b ? a : b);

  final kept = <String, Map<String, dynamic>>{};
  final removeIds = <Object>[];
  for (final e in existing) {
    final k = key(e);
    final sem = normSemester('${e['semester_code'] ?? ''}');
    if (incoming.containsKey(k)) {
      // The same course twice under two spellings: one stays.
      if (kept.containsKey(k)) {
        removeIds.add(e['id'] as Object);
      } else {
        kept[k] = e;
      }
    } else if (onSheet.contains(sem) && (semesterOrder(sem) ?? 0) < newest) {
      removeIds.add(e['id'] as Object);
    }
  }

  return (
    save: [
      for (final MapEntry(key: k, value: c) in incoming.entries)
        {
          'user_id': userId,
          // An existing row keeps its own spelling, so the save updates that row.
          'course_code': kept[k]?['course_code'] ?? c['course_code'],
          'semester_code': kept[k]?['semester_code'] ?? normSemester('${c['semester_code'] ?? ''}'),
          'grade': c['grade'],
          'grade_point': c['grade_point'],
          'credits': c['credits'],
        },
    ],
    removeIds: removeIds,
  );
}
