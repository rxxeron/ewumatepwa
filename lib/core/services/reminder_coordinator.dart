import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/data_providers.dart';
import '../../features/attendance/portal_attendance.dart';
import '../data/db/app_database.dart';
import '../data/repos/local_queries.dart';
import '../utils/course_utils.dart';
import 'local_notification_scheduler.dart';

/// Keeps class reminders in step with the routine inputs in the local database
/// (weekly grid, exceptions, calendar, reminder settings, semester dates).
///
/// Reschedules only when one of those rows changes (or the day changes — the
/// scheduler's checksum + date check makes any other run a no-op). Previously
/// this ran from every dashboard refresh.
class ReminderCoordinator {
  final Ref _ref;
  final AppDatabase _db;
  final String _userId;
  StreamSubscription<dynamic>? _sub;
  AppLifecycleListener? _lifecycle;
  Timer? _debounce;

  ReminderCoordinator(this._ref, this._db, this._userId);

  void start() {
    final q = _db.select(_db.syncedRows)
      ..where((t) =>
          t.tbl.isIn(const ['user_semester_states', 'schedule_exceptions', 'profiles', 'active_semester']) |
          t.tbl.like('calendar\\_%', escapeChar: '\\'));
    // First emission = current state (run once at start), then on every change.
    _sub = q.watch().listen((_) => _schedule());
    // A new day extends the rolling window.
    _lifecycle = AppLifecycleListener(onResume: _schedule);
  }

  /// Run again after something outside the database changed (attendance mode).
  void refresh() => _schedule();

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(_run()));
  }

  Future<void> _run() async {
    try {
      await _mergeBackgroundDeliveredKeys();

      final profile = await _db.getRow('profiles', _userId);
      if (profile == null) return;
      final track = CourseUtils.normalizeTrack('${profile['track'] ?? profile['semester_type'] ?? ''}');
      final local = LocalQueries(_db);
      final active = await local.activeSemester(track);
      final semCode = '${active?['current_semester_code'] ?? ''}';
      if (semCode.isEmpty) return;

      final grid = await local.weeklyGrid(_userId, semCode);
      final exceptions = await local.exceptions(_userId);
      final calendarTable = CourseUtils.semesterTable('calendar', semCode, cycleType: track);
      final events = await local.calendarEvents(calendarTable);
      final settings = profile['reminder_settings'];
      // The portal keeps attendance for students who sync it; only ask the others.
      final attendanceMode = await _ref.read(portalAttendanceServiceProvider).mode();

      await _ref.read(localNotificationSchedulerProvider).syncLocalReminders(
            userId: _userId,
            semesterCode: semCode,
            calendar: {
              'events': events,
              'classes_start_date': active?['classes_start_date'],
              'classes_end_date': active?['classes_end_date'],
            },
            weeklyGrid: grid,
            exceptions: exceptions,
            userReminderSettings: settings is Map ? Map<String, dynamic>.from(settings) : null,
            attendancePrompts: attendanceMode != AttendanceMode.portal,
          );
    } catch (e) {
      if (kDebugMode) debugPrint('[ReminderCoordinator] $e');
    }
  }

  /// The FCM background isolate records delivered alert keys in the local
  /// database (Hive must not be opened there); fold them into the scheduler's
  /// Hive map that its synchronous duplicate check reads.
  Future<void> _mergeBackgroundDeliveredKeys() async {
    final raw = await _db.getValue('delivered_alert_keys');
    if (raw == null || !Hive.isBoxOpen('routine_cache_box')) return;
    try {
      final fromBg = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final box = Hive.box('routine_cache_box');
      final merged = Map<String, dynamic>.from(box.get('delivered_alert_keys') as Map? ?? {})..addAll(fromBg);
      await box.put('delivered_alert_keys', merged);
      await _db.setValue('delivered_alert_keys', null);
    } catch (_) {}
  }

  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    _lifecycle?.dispose();
  }
}

final reminderCoordinatorProvider = Provider<ReminderCoordinator?>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null || kIsWeb) return null;
  final c = ReminderCoordinator(ref, ref.watch(appDatabaseProvider), uid)..start();
  ref.onDispose(c.dispose);
  return c;
});
