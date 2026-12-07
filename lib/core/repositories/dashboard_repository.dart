import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:ewumate/core/models/semester_analytics.dart';
import 'package:ewumate/core/models/user_semester_state.dart';
import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/sync/scope_catalog.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/utils/course_utils.dart';

part 'dashboard_repository.g.dart';

/// Semester analytics and state of the signed-in user, read from the local
/// database (scope `user:<uid>`). Both tables are derived on the server and
/// arrive with the next sync after the user's own changes.
class DashboardRepository {
  final AppDatabase _db;

  DashboardRepository(this._db);

  Future<Map<String, dynamic>?> _row(String table, String userId, String semesterCode) async {
    final rows = await _db.getRows(table, semester: normSemester(semesterCode));
    final local = rows.where((r) => r['user_id'] == userId).firstOrNull;
    if (local != null) return local;
    if (await _userScopeSynced(userId)) {
      // The first sync may have stored the row between the read above and this check.
      final again = await _db.getRows(table, semester: normSemester(semesterCode));
      return again.where((r) => r['user_id'] == userId).firstOrNull;
    }
    // New install: the user scope has not completed its first pull yet, so read
    // the row from the server once. After that, a missing local row is real.
    try {
      return await Supabase.instance.client
          .from(table)
          .select()
          .eq('user_id', userId)
          .eq('semester_code', CourseUtils.cleanSemester(semesterCode))
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _userScopeSynced(String userId) async {
    final state = await (_db.select(_db.syncScopes)
          ..where((t) => t.scope.equals(ScopeCatalog.userScope(userId))))
        .getSingleOrNull();
    return state?.cursor != null;
  }

  Future<SemesterAnalytics?> getAnalytics(String userId, String semesterCode) async {
    final row = await _row('semester_analytics', userId, semesterCode);
    return row == null ? null : SemesterAnalytics.fromJson(row);
  }

  Future<UserSemesterState?> getUserSemesterState(String userId, String semesterCode) async {
    final row = await _row('user_semester_states', userId, semesterCode);
    return row == null ? null : UserSemesterState.fromJson(row);
  }
}

@riverpod
DashboardRepository dashboardRepository(Ref ref) {
  return DashboardRepository(ref.watch(appDatabaseProvider));
}

// Quick provider to get dashboard state for current user.
// Assuming semester code is 'Spring2026' for testing purposes, but this should be fetched from active_semester later.
@riverpod
Future<SemesterAnalytics?> currentAnalytics(Ref ref) async {
  final repo = ref.watch(dashboardRepositoryProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;

  final semCode = ref.watch(currentSemesterCodeProvider).value ?? 'Spring2026';
  final safeSem = CourseUtils.cleanSemester(semCode);
  return repo.getAnalytics(user.id, safeSem);
}

@riverpod
Future<UserSemesterState?> currentSemesterState(
  Ref ref,
) async {
  final repo = ref.watch(dashboardRepositoryProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;

  final semCode = ref.watch(currentSemesterCodeProvider).value ?? 'Spring2026';
  final safeSem = CourseUtils.cleanSemester(semCode);
  return repo.getUserSemesterState(user.id, safeSem);
}
