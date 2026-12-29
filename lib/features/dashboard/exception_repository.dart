import '../../core/utils/course_utils.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/data/db/app_database.dart';
import '../../core/data/repos/local_writer.dart';
import '../../core/data/sync/outbox.dart';

/// Class cancellations, makeup and manual classes. Local-first: a change shows
/// immediately (also offline) and is queued for the server; a server rejection
/// is rolled back and listed under "Sync issues" instead of silently vanishing.
class ExceptionRepository {
  final AppDatabase _db;
  ExceptionRepository([AppDatabase? db]) : _db = db ?? AppDatabase.main;

  static const _table = 'schedule_exceptions';

  String? get _uid => Supabase.instance.client.auth.currentUser?.id;

  LocalWriter? get _writer {
    final uid = _uid;
    return uid == null ? null : LocalWriter(_db, Outbox(_db), uid);
  }

  /// All of the user's exceptions.
  Future<List<Map<String, dynamic>>> fetchExceptions({bool forceRefresh = false}) async {
    final uid = _uid;
    if (uid == null) return [];
    return (await _db.getRows(_table)).where((r) => r['user_id'] == uid).toList();
  }

  Future<void> _insert(Map<String, dynamic> row, String label) async {
    final w = _writer;
    if (w == null) return;
    await w.upsert(_table, {'id': const Uuid().v4(), 'user_id': w.userId, ...row}, label: label);
  }

  /// [sessionType] ('Theory' or 'Lab') cancels only that session; a lab and its
  /// lecture share the course code. Without it, every session that day goes.
  Future<void> addCancellation(String date, String courseCode, {bool pendingMakeup = false, String? sessionType}) => _insert({
        'type': 'cancel',
        'date': date,
        'course_code': courseCode,
        'metadata': {
          'pendingMakeup': pendingMakeup,
          if (sessionType != null) 'session_type': CourseUtils.normalizeSessionType(sessionType),
        },
      }, 'Cancel $courseCode${sessionType != null && CourseUtils.normalizeSessionType(sessionType) == 'Lab' ? ' lab' : ''} on $date');

  /// The session type a cancellation covers, or null for the whole day
  /// (older cancellations saved before session types).
  static String? cancelledSessionType(Map<String, dynamic> ex) {
    final m = ex['metadata'];
    final t = m is Map ? m['session_type']?.toString() : null;
    return (t == null || t.isEmpty) ? null : CourseUtils.normalizeSessionType(t);
  }

  /// Whether cancellation [ex] covers a session of [sessionType].
  static bool cancelCovers(Map<String, dynamic> ex, String sessionType) {
    final t = cancelledSessionType(ex);
    return t == null || t == CourseUtils.normalizeSessionType(sessionType);
  }

  Future<void> addMakeupClass({
    required String date,
    required String courseCode,
    required String courseName,
    required String startTime,
    required String endTime,
    required String room,
    String? faculty,
  }) =>
      _insert({
        'type': 'makeup',
        'date': date,
        'course_code': courseCode,
        'course_name': courseName,
        'start_time': startTime,
        'end_time': endTime,
        'room': room,
        'faculty': faculty,
        'metadata': <String, dynamic>{},
      }, 'Makeup class $courseCode on $date');

  Future<void> addManualClass({
    required String date,
    required String courseCode,
    required String courseName,
    required String startTime,
    required String endTime,
    required String room,
    String? faculty,
  }) =>
      _insert({
        'type': 'manual',
        'date': date,
        'course_code': courseCode,
        'course_name': courseName,
        'start_time': startTime,
        'end_time': endTime,
        'room': room,
        'faculty': faculty,
        'metadata': <String, dynamic>{},
      }, 'Class $courseCode on $date');

  /// Mark a pending makeup as resolved (called when the makeup is actually scheduled).
  /// The metadata is replaced as a whole, so the session type goes along: without
  /// it a cancelled lab would cancel the theory class of that day too.
  Future<void> resolvePendingMakeup(String originalExceptionId, {String? sessionType}) async {
    await _writer?.update(_table, originalExceptionId, {
      'metadata': {
        'pendingMakeup': false,
        if (sessionType != null) 'session_type': CourseUtils.normalizeSessionType(sessionType),
      }
    }, label: 'Resolve makeup');
  }

  /// Remove an exception completely (undo cancel).
  Future<void> removeException(String id) async {
    await _writer?.delete(_table, id, label: 'Undo class change');
  }
}
