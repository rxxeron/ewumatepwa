import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/web/session_passwords.dart';
import '../../core/services/reminder_coordinator.dart';
import '../../core/utils/course_utils.dart';
import '../semester_progress/semester_progress_repository.dart';

/// How a student keeps class attendance: synced from the EWU portal, or marked
/// by hand. Unset until the student picks one on the dashboard.
enum AttendanceMode { portal, manual }

/// Result of one portal attendance sync.
class PortalAttendanceResult {
  final int courses;
  final int sessions;
  final String? semesterName;
  const PortalAttendanceResult(this.courses, this.sessions, this.semesterName);
}

/// Merges portal classes into a course's `marks_data.attendance` map.
///
/// The portal is the record for every class it lists, so those keys are
/// overwritten; classes marked by hand that the portal does not list stay.
/// Keys follow the app's `yyyy-MM-dd_Theory|Lab` form.
Map<String, dynamic> mergePortalAttendance(
  Map<String, dynamic> attendance,
  List<dynamic> sessions, {
  Map<String, dynamic>? summary,
  DateTime? syncedAt,
}) {
  final out = Map<String, dynamic>.from(attendance);
  final dates = Map<String, dynamic>.from(out['dates'] ?? {});
  final types = Map<String, dynamic>.from(out['types'] ?? {});

  for (final s in sessions) {
    final date = '${s['date'] ?? ''}';
    final status = '${s['status'] ?? ''}';
    if (date.isEmpty || (status != 'joined' && status != 'missed')) continue;
    final type = CourseUtils.normalizeSessionType('${s['type'] ?? 'Theory'}');
    final key = '${date}_$type';
    dates[key] = status;
    types[key] = type;
  }

  out['dates'] = dates;
  out['types'] = types;
  out['portal'] = {
    ...?summary,
    'synced_at': (syncedAt ?? DateTime.now()).toUtc().toIso8601String(),
  };
  return out;
}

/// The portal password. Kept in memory, never in the browser.
class PortalPasswordStore {
  static const key = 'portal_local_saved_password';

  static Future<String?> read() async => SessionPasswords.read(key);
  static Future<void> write(String password) async => SessionPasswords.write(key, password);
  static Future<void> clear() async => SessionPasswords.remove(key);
}

final portalAttendanceServiceProvider = Provider((ref) => PortalAttendanceService(ref));

class PortalAttendanceService {
  final Ref _ref;
  PortalAttendanceService(this._ref);

  // Shared with the Portal Sync screen's "remember me" (kept on this device only).
  static const _kRemember = 'portal_remember_credentials';
  static const _kId = 'portal_local_saved_id';
  // Sign-out leaves the saved login on the phone, so one-tap sync only uses it for
  // the account that saved it: never another student's attendance.
  static const _kOwner = 'portal_login_owner';

  String get _uid => Supabase.instance.client.auth.currentUser?.id ?? '';
  String get _kMode => 'attendance_mode_$_uid';
  String get _kLastSync => 'attendance_portal_last_sync_$_uid';

  bool _ownsLogin(SharedPreferences p) => _uid.isNotEmpty && p.getString(_kOwner) == _uid;

  Future<AttendanceMode?> mode() async {
    final v = (await SharedPreferences.getInstance()).getString(_kMode);
    return AttendanceMode.values.where((m) => m.name == v).firstOrNull;
  }

  Future<void> setMode(AttendanceMode m) async {
    await (await SharedPreferences.getInstance()).setString(_kMode, m.name);
    // End-of-class prompts are only for attendance marked by hand.
    _ref.read(reminderCoordinatorProvider)?.refresh();
  }

  Future<bool> hasCredentials() async {
    final p = await SharedPreferences.getInstance();
    return _ownsLogin(p) && (p.getString(_kId) ?? '').isNotEmpty && (await PortalPasswordStore.read() ?? '').isNotEmpty;
  }

  Future<String?> savedStudentId() async {
    final p = await SharedPreferences.getInstance();
    return _ownsLogin(p) ? p.getString(_kId) : null;
  }

  Future<void> saveCredentials(String studentId, String password) async {
    final p = await SharedPreferences.getInstance();
    await PortalPasswordStore.write(password.trim());
    await p.setBool(_kRemember, true);
    await p.setString(_kId, studentId.trim());
    await p.setString(_kOwner, _uid);
  }

  Future<void> forgetCredentials() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kRemember, false);
    await p.remove(_kId);
    await PortalPasswordStore.clear();
    await p.remove(_kOwner);
  }

  Future<DateTime?> lastSync() async {
    final v = (await SharedPreferences.getInstance()).getString(_kLastSync);
    return v == null ? null : DateTime.tryParse(v)?.toLocal();
  }

  /// One tap: logs in to the portal with the saved login and imports attendance.
  /// [studentId]/[password] override the saved ones (first-time setup).
  Future<PortalAttendanceResult> sync({String? studentId, String? password}) async {
    final p = await SharedPreferences.getInstance();
    final saved = _ownsLogin(p);
    final id = (studentId ?? (saved ? p.getString(_kId) : null) ?? '').trim();
    final pw = (password ?? (saved ? await PortalPasswordStore.read() : null) ?? '').trim();
    if (id.isEmpty || pw.isEmpty) {
      throw const PortalAttendanceException('Set up your portal login first.');
    }

    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    final res = await http
        .post(
          Uri.parse('${AppConfig.getAzureFunctionUrl}/api/portal_attendance_sync'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'student_id': id, 'password': pw}),
        )
        .timeout(const Duration(seconds: 45))
        .onError<TimeoutException>((_, __) =>
            throw const PortalAttendanceException('The portal is slow right now. Try again.'))
        .onError<http.ClientException>((_, __) =>
            throw const PortalAttendanceException('No connection. Check your internet and try again.'));

    Map<String, dynamic> body = const {};
    try {
      body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    } catch (_) {}
    if (res.statusCode != 200) {
      final msg = '${body['error'] ?? body['message'] ?? ''}';
      throw PortalAttendanceException(
          msg.isNotEmpty ? msg : 'The portal did not answer (${res.statusCode}). Try again.');
    }

    final result = await apply(body['attendance']);
    await p.setString(_kLastSync, DateTime.now().toIso8601String());
    return result;
  }

  /// Writes a portal attendance payload (from this sync or the full Portal Sync)
  /// into the student's course marks.
  Future<PortalAttendanceResult> apply(dynamic attendance) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null || attendance is! Map) return const PortalAttendanceResult(0, 0, null);
    final semCode = '${attendance['semester_code'] ?? ''}';
    final courses = (attendance['courses'] as List?) ?? const [];
    if (semCode.isEmpty || courses.isEmpty) {
      return PortalAttendanceResult(0, 0, attendance['semester_name'] as String?);
    }

    final repo = _ref.read(semesterProgressRepositoryProvider);
    final rows = await repo.getSemesterProgressData(uid, semCode);
    var nCourses = 0;
    var nSessions = 0;

    for (final c in courses) {
      final code = '${c['course_code'] ?? ''}';
      final sessions = (c['sessions'] as List?) ?? const [];
      if (code.isEmpty || sessions.isEmpty) continue;

      final row = rows.firstWhere(
        (r) => CourseUtils.areEquivalent('${r['course_code']}', code),
        orElse: () => {'course_code': code, 'semester_code': semCode, 'course_name': c['course_name']},
      );
      final updated = Map<String, dynamic>.from(row);
      final marksData = Map<String, dynamic>.from(updated['marks_data'] ?? {});
      marksData['attendance'] = mergePortalAttendance(
        Map<String, dynamic>.from(marksData['attendance'] ?? {}),
        sessions,
        summary: {
          'total': c['total'],
          'present': c['present'],
          'absent': c['absent'],
          'percentage': c['percentage'],
        },
      );
      updated['marks_data'] = marksData;
      await repo.saveCourseMarks(uid, semCode, updated);
      nCourses++;
      nSessions += sessions.length;
    }
    return PortalAttendanceResult(nCourses, nSessions, attendance['semester_name'] as String?);
  }
}

class PortalAttendanceException implements Exception {
  final String message;
  const PortalAttendanceException(this.message);
  @override
  String toString() => message;
}
