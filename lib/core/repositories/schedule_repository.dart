import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/enrollment.dart';
import '../data/data_providers.dart';
import '../data/db/app_database.dart';
import '../data/sync/scope_catalog.dart';
import '../providers/supabase_provider.dart';

class ScheduleRepository {
  final SupabaseClient _supabase;
  final AppDatabase _db;

  ScheduleRepository(this._supabase, this._db);

  /// The user's enrollments in a semester, from the local database (scope
  /// `user:<uid>`). The server is read only before that scope's first pull
  /// (new install); after it, an empty local result is the real answer.
  Future<List<Enrollment>> getEnrollments(
    String userId,
    String semesterCode,
  ) async {
    Future<List<Map<String, dynamic>>> local() async =>
        (await _db.getRows('enrollments', semester: normSemester(semesterCode)))
            .where((r) => r['user_id'] == userId)
            .toList();
    var rows = await local();
    if (rows.isEmpty && await _db.isScopeSynced(ScopeCatalog.userScope(userId))) {
      // The first sync may have stored rows between the read above and this check.
      rows = await local();
    } else if (rows.isEmpty) {
      final response = await _supabase
          .from('enrollments')
          .select()
          .eq('user_id', userId)
          .eq('semester_code', semesterCode);
      rows = (response as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return rows.map(Enrollment.fromJson).toList();
  }

  Future<void> saveSchedule({
    required String userId,
    required String semesterCode,
    required Map<String, dynamic> combinationData,
  }) async {
    await _supabase.from('user_drafts').upsert({
      'user_id': userId,
      'semester_code': semesterCode,
      'combination_data': combinationData,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getSavedSchedules(String userId) async {
    try {
      final response = await _supabase
          .from('user_drafts')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      return (response as List).cast<Map<String, dynamic>>();
    } catch (e) {
      if (kDebugMode) print("DEBUG: Error fetching saved schedules: $e");
      rethrow;
    }
  }

  Future<void> deleteDraft(String userId, String semesterCode) async {
    await _supabase
        .from('user_drafts')
        .delete()
        .eq('user_id', userId)
        .eq('semester_code', semesterCode);
  }
}

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  return ScheduleRepository(ref.watch(supabaseClientProvider), ref.watch(appDatabaseProvider));
});
