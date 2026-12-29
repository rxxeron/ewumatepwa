import 'package:ewumate/core/utils/normalize.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/data/data_providers.dart';
import '../../core/data/db/app_database.dart';
import '../../core/data/repos/marks_local.dart';
import '../../core/data/sync/outbox.dart';
import '../../core/repositories/auth_repository.dart';

final semesterProgressRepositoryProvider = Provider((ref) => SemesterProgressRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(outboxProvider),
    ));

/// Marks/attendance per course, from the local database. Saves are applied
/// locally at once and synced by the outbox (offline-safe).
class SemesterProgressRepository {
  final MarksLocal _marks;
  SemesterProgressRepository(AppDatabase db, Outbox outbox) : _marks = MarksLocal(db, outbox);

  Future<List<Map<String, dynamic>>> getSemesterProgressData(String userId, String semesterCode) =>
      _marks.semesterRows(userId, semesterCode);

  Stream<List<Map<String, dynamic>>> watchSemesterProgressData(String userId, String semesterCode) =>
      _marks.watchSemesterRows(userId, semesterCode);

  Future<void> saveCourseMarks(String userId, String semesterCode, Map<String, dynamic> data) async {
    await _marks.save(userId, semesterCode, data,
        normalizeCode: normCourse);
  }
}

/// Re-emits whenever the semester's marks or enrollments change locally (edits, sync).
final semesterProgressDataProvider =
    StreamProvider.family<List<Map<String, dynamic>>, String>((ref, semesterCode) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const []);
  return ref.watch(semesterProgressRepositoryProvider).watchSemesterProgressData(user.id, semesterCode);
});
