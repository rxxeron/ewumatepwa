import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ewumate/core/data/repos/local_writer.dart';
import 'package:ewumate/core/utils/normalize.dart';

export 'package:ewumate/core/utils/normalize.dart' show semesterLabel;
import 'package:ewumate/core/providers/academic_providers.dart';

/// Every semester the student has: the semesters of their [rows]
/// (enrollments, completed courses and course marks, `semester_code` or `semester`) plus the
/// [current] and [next] semester. Keys are normalized with [normSemester] so
/// "Fall 2026", "FALL_2026" and "fall2026" are one entry, and the list is
/// newest first; keys that are not a known term come last, alphabetically.
List<String> studentSemesterOptions(
  Iterable<Map<String, dynamic>> rows, {
  String? current,
  String? next,
}) {
  final keys = <String>{
    for (final s in [current, next, for (final r in rows) r['semester_code'] ?? r['semester']])
      if (s is String && normSemester(s).isNotEmpty) normSemester(s),
  };
  return keys.toList()
    ..sort((a, b) {
      final oa = semesterOrder(a), ob = semesterOrder(b);
      if (oa != null && ob != null) return ob.compareTo(oa);
      if (oa != null) return -1;
      if (ob != null) return 1;
      return a.compareTo(b);
    });
}

/// The signed-in student's semesters for the semester picker, newest first.
final studentSemestersProvider = FutureProvider<List<String>>((ref) async {
  final enrollments = await ref.watch(localRowsProvider(('enrollments', null)).future);
  final completed = await ref.watch(localRowsProvider(('completed_courses', null)).future);
  // Marks stay after the last enrollment of a semester is dropped.
  final marks = await ref.watch(localRowsProvider(('semester_course_marks', null)).future);
  final state = await ref.watch(academicStateProvider.future);
  return studentSemesterOptions(
    [...enrollments, ...completed, ...marks],
    current: state?.currentSemesterCode,
    next: state?.nextSemesterCode,
  );
});
