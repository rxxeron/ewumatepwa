import '../utils/calendar_days.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'notification_plugin.dart';

import '../utils/time_utils.dart';
import '../utils/course_utils.dart';
import '../../features/dashboard/exception_repository.dart';
import 'routine_cache_service.dart';

final localNotificationSchedulerProvider = Provider<LocalNotificationScheduler>((ref) {
  final scheduler = LocalNotificationScheduler(ref);
  return scheduler;
});

class LocalNotificationScheduler {
  final Ref _ref;
  final FlutterLocalNotificationsPlugin _notifications = NotificationPlugin.instance;
  final SupabaseClient _supabase = Supabase.instance.client;

  static const String channelId = 'ewumate_high_priority_reminders_v2';
  static const String channelName = 'Task Reminders (V2)';
  static const String channelDesc = 'Notifications for class and task timing';

  static const String _scheduledKeysBoxKey = 'active_scheduled_keys';
  static const String _deliveredKeysBoxKey = 'delivered_alert_keys';

  bool _tzInitialized = false;
  bool _isPluginInitialized = false;

  LocalNotificationScheduler(this._ref) {
    _initTimezone();
  }

  static void _onTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    try {
      final alertKey = (jsonDecode(payload) as Map)['alert_key'] as String?;
      if (alertKey != null && alertKey.isNotEmpty) _instance?.markAlertDelivered(alertKey);
    } catch (_) {}
  }

  static LocalNotificationScheduler? _instance;

  Future<void> ensureInitialized() async {
    _initTimezone();
    if (_isPluginInitialized) return;
    try {
      _instance = this;
      // Shared init: keeps FCMService's tap handler working too (no more overwrite).
      NotificationPlugin.addTapListener(_onTap);
      await NotificationPlugin.ensureInitialized();
      final androidImplementation = _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

      // Proactively request exact alarm permissions if needed on Android 13/14+
      try {
        await androidImplementation?.requestExactAlarmsPermission();
      } catch (_) {}

      _isPluginInitialized = true;
    } catch (e) {
      if (kDebugMode) debugPrint('[LocalNotificationScheduler] ensureInitialized error: $e');
    }
  }

  void _initTimezone() {
    if (!_tzInitialized) {
      try {
        tz.initializeTimeZones();
        // Configure local timezone location for Bangladesh Standard Time (BST, UTC+6)
        try {
          tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
        } catch (_) {}
        _tzInitialized = true;
      } catch (e) {
        if (kDebugMode) debugPrint('[LocalNotificationScheduler] Timezone init error: $e');
      }
    }
  }

  /// Deterministic Notification ID from alertKey
  int getNotificationId(String alertKey) {
    return alertKey.hashCode.abs() % 2147483647;
  }

  /// Checks if an alert key was scheduled or recently triggered locally (Anti-Duplication)
  /// Only suppresses FCM push if:
  /// 1. The alarm was already marked delivered in the last 45 minutes, OR
  /// 2. The local alarm is scheduled to trigger within a narrow window (-2 min to +15 min).
  /// Future alarms (e.g. 2 days ahead) will NOT suppress valid push alerts.
  bool isRecentlyScheduledOrDelivered(String alertKey) {
    if (alertKey.isEmpty) return false;
    try {
      if (!Hive.isBoxOpen('routine_cache_box')) return false;
      final box = Hive.box('routine_cache_box');

      // Check delivered keys (within last 45 minutes)
      final delivered = box.get(_deliveredKeysBoxKey) as Map<dynamic, dynamic>? ?? {};
      final deliveredTimeStr = delivered[alertKey] as String?;
      if (deliveredTimeStr != null) {
        final dt = DateTime.tryParse(deliveredTimeStr);
        if (dt != null && DateTime.now().difference(dt).inMinutes < 45) {
          return true;
        }
      }

      // Check active scheduled keys within active trigger window
      final scheduled = box.get(_scheduledKeysBoxKey) as Map<dynamic, dynamic>? ?? {};

      // If this incoming push is for a course/date where a 5m reminder is scheduled locally (back-to-back),
      // suppress any stale higher-minute push alerts (e.g. 60m, 30m, 15m, 10m)!
      if (alertKey.startsWith('c_') && !alertKey.startsWith('c_5m:')) {
        final parts = alertKey.split(':');
        if (parts.length >= 3) {
          final coursePart = parts[1];
          final datePart = parts[2];
          final fiveMinKey = 'c_5m:$coursePart:$datePart';
          if (scheduled.containsKey(fiveMinKey)) {
            return true;
          }
        }
      }

      final scheduledTimeStr = scheduled[alertKey] as String?;
      if (scheduledTimeStr != null) {
        final st = DateTime.tryParse(scheduledTimeStr);
        if (st != null) {
          final diffMins = DateTime.now().difference(st).inMinutes;
          // Suppress FCM ONLY if local alarm was scheduled within -2 to +15 minutes
          if (diffMins >= -2 && diffMins <= 15) {
            return true;
          }
        }
      }
    } catch (_) {}
    return false;
  }

  /// Scans Android active notifications currently sitting in the system tray and marks them delivered in Supabase
  Future<void> syncActiveDeliveredNotifications() async {
    try {
      final androidPlugin = _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        final activeNotifs = await androidPlugin.getActiveNotifications();
        for (final notif in activeNotifs) {
          final tag = notif.tag;
          if (tag != null && tag.isNotEmpty && tag.startsWith('c_')) {
            await markAlertDelivered(tag);
          }
        }
      }
    } catch (_) {}
  }

  /// Records an alert key as delivered locally and syncs to Supabase log
  Future<void> markAlertDelivered(String alertKey) async {
    try {
      if (!Hive.isBoxOpen('routine_cache_box')) return;
      final box = Hive.box('routine_cache_box');
      final delivered = Map<String, dynamic>.from(box.get(_deliveredKeysBoxKey) as Map? ?? {});
      delivered[alertKey] = DateTime.now().toIso8601String();

      // Clean up entries older than 24 hours
      final cutoff = DateTime.now().subtract(const Duration(hours: 24));
      delivered.removeWhere((k, v) {
        final dt = DateTime.tryParse(v.toString());
        return dt == null || dt.isBefore(cutoff);
      });

      await box.put(_deliveredKeysBoxKey, delivered);

    } catch (_) {}
  }

  /// Cancels all pending notifications
  Future<void> cancelAllNotifications() async {
    try {
      await ensureInitialized();
      await _notifications.cancelAll();
      if (Hive.isBoxOpen('routine_cache_box')) {
        await Hive.box('routine_cache_box').delete(_scheduledKeysBoxKey);
      }
      if (kDebugMode) debugPrint('[LocalNotificationScheduler] Cancelled all pending notifications.');
    } catch (e) {
      if (kDebugMode) debugPrint('[LocalNotificationScheduler] Error cancelling notifications: $e');
    }
  }

  /// Format remaining minutes to human readable string matching alert-scheduler
  String _formatRemainingTime(int minutes) {
    if (minutes < 60) {
      return '$minutes minute${minutes == 1 ? '' : 's'}';
    }
    final hours = minutes ~/ 60;
    final remainingMins = minutes % 60;
    if (remainingMins == 0) {
      return '$hours hour${hours == 1 ? '' : 's'}';
    }
    return '$hours hour${hours == 1 ? '' : 's'} $remainingMins minute${remainingMins == 1 ? '' : 's'}';
  }

  /// When a class ends, in minutes since midnight. Falls back to the usual EWU
  /// length (lab 180 min, theory 90) if the end time is missing or not after the start.
  static int classEndMinutes(Map<String, dynamic> c) {
    final start = TimeUtils.parseTime((c['startTime'] ?? c['start_time'] ?? '').toString());
    final endTime = (c['endTime'] ?? c['end_time'] ?? '').toString().trim();
    final range = (c['time'] ?? '').toString().trim();
    var end = 0;
    if (endTime.isNotEmpty && endTime != 'TBA') {
      end = TimeUtils.parseTime(endTime.split('-').last.trim());
    } else if (range.contains('-')) {
      end = TimeUtils.parseTime(range.split('-').last.trim());
    }
    if (end <= start || end >= 1440) {
      end = start + ((c['type'] ?? '').toString().toLowerCase().contains('lab') ? 180 : 90);
    }
    return end;
  }

  /// Schedules one notification, exact if the OS allows it.
  Future<void> _scheduleAt({
    required String alertKey,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required String courseCode,
    String? url,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@drawable/ic_notification',
        tag: alertKey, // Android groups/replaces identical tags
        category: AndroidNotificationCategory.reminder,
        audioAttributesUsage: AudioAttributesUsage.notificationEvent,
      ),
      iOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
    );
    Future<void> schedule(AndroidScheduleMode mode) => _notifications.zonedSchedule(
          id: getNotificationId(alertKey),
          title: title,
          body: body,
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: mode,
          payload: jsonEncode({
            'title': title,
            'body': body,
            'alert_key': alertKey,
            'course_code': courseCode,
            'trigger_time': when.toIso8601String(),
            if (url != null) 'url': url,
          }),
        );
    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      // Exact alarm permission denied by the OS
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  /// Synchronizes local class reminders for the rolling 7-day window.
  /// With [attendancePrompts], also asks for attendance when each class ends.
  /// Uses the 3 pillars and verifies checksum & date. If unchanged, skips re-scheduling.
  Future<int> syncLocalReminders({
    required String userId,
    required String semesterCode,
    required Map<String, dynamic> calendar,
    required Map<String, dynamic> weeklyGrid,
    required List<dynamic> exceptions,
    Map<String, dynamic>? userReminderSettings,
    bool attendancePrompts = false,
    bool forceReschedule = false,
  }) async {
    // If weekly grid is completely empty, skip to prevent wiping alarms on network/cache glitches
    if (weeklyGrid.isEmpty) {
      if (kDebugMode) {
        debugPrint('[LocalNotificationScheduler] weeklyGrid is empty. Skipping reminder sync to preserve existing alarms.');
      }
      return 0;
    }

    await ensureInitialized();
    await syncActiveDeliveredNotifications();

    final cacheService = _ref.read(routineCacheServiceProvider);
    final dhaka = tz.getLocation('Asia/Dhaka');
    final nowDhaka = tz.TZDateTime.now(dhaka);
    final todayDhaka = tz.TZDateTime(dhaka, nowDhaka.year, nowDhaka.month, nowDhaka.day);
    final todayStr = DateFormat('yyyy-MM-dd').format(todayDhaka);

    final newChecksum = cacheService.calculateChecksum(
      calendar: calendar,
      weeklyGrid: weeklyGrid,
      exceptions: exceptions,
      // Part of the checksum, so switching attendance mode reschedules.
      userReminderSettings: {...?userReminderSettings, '_attendance_prompts': attendancePrompts},
    );

    final shouldRun = cacheService.shouldReschedule(
      userId: userId,
      semesterCode: semesterCode,
      newChecksum: newChecksum,
      todayDateStr: todayStr,
      forceReschedule: forceReschedule,
    );

    if (!shouldRun) {
      if (kDebugMode) {
        debugPrint('[LocalNotificationScheduler] Checksum and date ($todayStr) unchanged. Skipping re-schedule.');
      }
      return 0; // Cache hit - no need to reschedule
    }

    // Clear previous scheduled alarms before deploying fresh rolling 7-day schedule
    await cancelAllNotifications();

    // Resolve start & end limits
    DateTime? startDate = DateTime.tryParse(calendar['classes_start_date']?.toString() ?? '');
    DateTime? endDate = DateTime.tryParse(calendar['classes_end_date']?.toString() ?? '');
    startDate ??= todayDhaka.subtract(const Duration(days: 30));
    endDate ??= todayDhaka.add(const Duration(days: 60));

    // Build holiday lookup
    final calendarDays = CalendarDays.fromEvents(calendar['events'] as List? ?? calendar['holidays'] as List? ?? []);
    final Set<String> holidayDates = calendarDays.holidays;

    // Build exceptions lookup
    final Map<String, Set<String>> cancelledClasses = {}; // "YYYY-MM-DD:COURSE_CODE" -> session types, '*' = all
    final List<Map<String, dynamic>> makeupClasses = [];

    for (final ex in exceptions) {
      final dateStr = ex['date']?.toString() ?? '';
      final cCode = normCourse((ex['course_code'] ?? ex['courseCode'] ?? '').toString());
      final type = ex['type']?.toString();
      if (dateStr.isNotEmpty) {
        if (type == 'cancel') {
          (cancelledClasses['$dateStr:$cCode'] ??= {}).add(ExceptionRepository.cancelledSessionType(Map<String, dynamic>.from(ex as Map)) ?? '*');
        } else if (type == 'makeup' || type == 'manual') {
          makeupClasses.add({
            'courseCode': cCode,
            'courseName': ex['course_name'] ?? ex['courseName'] ?? 'Makeup Class',
            'startTime': ex['start_time'] ?? ex['startTime'] ?? '',
            'endTime': ex['end_time'] ?? ex['endTime'] ?? '',
            'room': ex['room'] ?? 'TBA',
            'type': ex['session_type'] ?? ex['sessionType'],
            'dateStr': dateStr,
          });
        }
      }
    }

    final Map<String, String> scheduledKeysMap = {};
    int scheduledCount = 0;
    DateTime? earliestNextAlert;

    // Schedule the next 14 rolling days (Day 0 = today): a phone left offline for a week keeps its reminders.
    for (int offset = 0; offset < 14; offset++) {
      final targetDate = todayDhaka.add(Duration(days: offset));
      final dateStr = DateFormat('yyyy-MM-dd').format(targetDate);
      final dayName = calendarDays.routineDay(targetDate);

      if (targetDate.isBefore(startDate) || targetDate.isAfter(endDate)) continue;
      if (holidayDates.contains(dateStr)) continue;

      final dayClasses = weeklyGrid[dayName] as List? ?? [];
      final dayMakeups = makeupClasses.where((m) => m['dateStr'] == dateStr).toList();

      final List<Map<String, dynamic>> allDayClasses = [
        ...dayClasses.map((c) => {...Map<String, dynamic>.from(c as Map), 'isMakeup': false}),
        ...dayMakeups.map((c) => {...c, 'isMakeup': true}),
      ];

      // Filter cancellations
      final activeClasses = <Map<String, dynamic>>[];
      for (final c in allDayClasses) {
        final cCode = normCourse((c['courseCode'] ?? c['course_code'] ?? '').toString());
        final cancelled = cancelledClasses['$dateStr:$cCode'];
        if (cancelled != null && c['isMakeup'] != true) {
          final sType = CourseUtils.normalizeSessionType(c['type']?.toString() ??
              (CourseUtils.isLab((c['startTime'] ?? c['start_time'] ?? '').toString(), (c['endTime'] ?? c['end_time'] ?? '').toString(), cCode) ? 'Lab' : 'Theory'));
          if (cancelled.contains('*') || cancelled.contains(sType)) continue;
        }
        activeClasses.add(c);
      }

      if (activeClasses.isEmpty) continue;

      // Sort chronologically by start time
      activeClasses.sort((a, b) {
        final aStart = TimeUtils.parseTime(a['startTime'] ?? a['start_time'] ?? '');
        final bStart = TimeUtils.parseTime(b['startTime'] ?? b['start_time'] ?? '');
        return aStart.compareTo(bStart);
      });

      for (int i = 0; i < activeClasses.length; i++) {
        final c = activeClasses[i];
        final cCode = normCourse((c['courseCode'] ?? c['course_code'] ?? '').toString());
        final startTimeStr = (c['startTime'] ?? c['start_time'] ?? '').toString();
        final room = (c['room'] ?? c['venue'] ?? 'TBA').toString();
        final isMakeup = c['isMakeup'] == true;

        if (startTimeStr.isEmpty) continue;

        final currentStartMinutes = TimeUtils.parseTime(startTimeStr);
        final startH = currentStartMinutes ~/ 60;
        final startM = currentStartMinutes % 60;

        final classStartTz = tz.TZDateTime(
          dhaka,
          targetDate.year,
          targetDate.month,
          targetDate.day,
          startH,
          startM,
        );

        final isFirstClass = (i == 0);
        int gapMinutes = 9999;
        if (!isFirstClass) {
          final prevClass = activeClasses[i - 1];
          final prevEndMinutes = classEndMinutes(prevClass);

          gapMinutes = (currentStartMinutes - prevEndMinutes).clamp(0, 9999);
        }

        // Gap-aware notification slots matching alert-scheduler
        List<int> configuredMinutes = [];

        if (isFirstClass) {
          // Rule 1: 1st class -> [60, 30, 15] + custom
          List<int> baseSlots = [60, 30, 15];
          if (userReminderSettings != null) {
            final custom = userReminderSettings[cCode];
            if (custom is List) {
              final customNums = custom.map((e) => int.tryParse(e.toString()) ?? 0).where((n) => n > 0 && n <= 300).toList();
              baseSlots = {...baseSlots, ...customNums}.toList();
            }
          }
          baseSlots.sort((a, b) => b.compareTo(a));
          configuredMinutes = baseSlots;
        } else if (gapMinutes > 30) {
          // Rule 2: Gap > 30 mins -> [30, 15] (filtered by gap)
          List<int> baseSlots = [30, 15].where((m) => m <= gapMinutes).toList();
          if (userReminderSettings != null) {
            final custom = userReminderSettings[cCode];
            if (custom is List) {
              final customNums = custom.map((e) => int.tryParse(e.toString()) ?? 0).where((n) => n > 0 && n <= gapMinutes).toList();
              baseSlots = {...baseSlots, ...customNums}.toList();
            }
          }
          baseSlots.sort((a, b) => b.compareTo(a));
          configuredMinutes = baseSlots;
        } else {
          // Rule 3: Back-to-back class (gap <= 30 mins) -> STRICTLY 5 mins
          configuredMinutes = [5];
        }

        for (final m in configuredMinutes) {
          final scheduledTz = classStartTz.subtract(Duration(minutes: m));
          if (scheduledTz.isBefore(nowDhaka)) continue; // Past trigger time

          final alertKey = 'c_${m}m:$cCode:$dateStr';
          final timeLeftText = _formatRemainingTime(m);

          final title = isMakeup
              ? 'Upcoming Class: $cCode in $timeLeftText'
              : 'Class in $timeLeftText: $cCode';

          final body = isMakeup
              ? 'Your $cCode class starts in $timeLeftText (at $startTimeStr) in $room (Makeup/Manual).'
              : 'Your $cCode class starts in $timeLeftText (at $startTimeStr) in $room.';

          try {
            await _scheduleAt(alertKey: alertKey, title: title, body: body, when: scheduledTz, courseCode: cCode);

            scheduledKeysMap[alertKey] = scheduledTz.toIso8601String();
            scheduledCount++;

            if (earliestNextAlert == null || scheduledTz.isBefore(earliestNextAlert)) {
              earliestNextAlert = scheduledTz;
            }
          } catch (e) {
            if (kDebugMode) debugPrint('[LocalNotificationScheduler] Error scheduling $alertKey: $e');
          }
        }

        // Attendance prompt as the class ends (the dashboard lists it from then on).
        if (attendancePrompts) {
          final end = classEndMinutes(c);
          final endTz = tz.TZDateTime(
              dhaka, targetDate.year, targetDate.month, targetDate.day, end ~/ 60, end % 60);
          if (endTz.isAfter(nowDhaka)) {
            final isLab = CourseUtils.normalizeSessionType(c['type']?.toString()) == 'Lab';
            try {
              await _scheduleAt(
                alertKey: 'att:$cCode:${isLab ? 'Lab' : 'Theory'}:$dateStr:$end',
                title: '$cCode ${isLab ? 'lab' : 'class'} finished',
                body: 'Did you attend? Tap to mark your attendance.',
                when: endTz,
                courseCode: cCode,
                url: '/dashboard',
              );
            } catch (e) {
              if (kDebugMode) debugPrint('[LocalNotificationScheduler] Error scheduling attendance prompt: $e');
            }
          }
        }
      }
    }

    // Persist scheduled keys map in Hive
    try {
      if (Hive.isBoxOpen('routine_cache_box')) {
        await Hive.box('routine_cache_box').put(_scheduledKeysBoxKey, scheduledKeysMap);
      }
    } catch (_) {}

    // Save cache, new checksum & scheduled rolling date
    await cacheService.saveRoutineCache(
      userId: userId,
      semesterCode: semesterCode,
      calendar: calendar,
      weeklyGrid: weeklyGrid,
      exceptions: exceptions,
      checksum: newChecksum,
      scheduledDateStr: todayStr,
    );

    // One heartbeat per device: the server skips class reminders this covers.
    await _reportCoverage(
      until: todayDhaka.add(const Duration(days: 14)),
      scheduledCount: scheduledCount,
    );

    if (kDebugMode) {
      debugPrint('[LocalNotificationScheduler] Deployed $scheduledCount local notifications for 7-day window.');
    }

    return scheduledCount;
  }

  /// Tells the server how far ahead this device's class reminders are
  /// scheduled (sync_report_local_alerts). Without a report, or with
  /// notifications turned off, the server keeps pushing them.
  Future<void> _reportCoverage({
    required DateTime until,
    required int scheduledCount,
  }) async {
    if (kIsWeb) return;
    try {
      final enabled = await NotificationPlugin.areNotificationsEnabled();
      final token = await NotificationPlugin.fcmToken();
      if (token == null) return;
      final pkg = await PackageInfo.fromPlatform();
      await _supabase.rpc('sync_report_local_alerts', params: {
        'p_token': token,
        // Notifications off: report no coverage so the server push is kept.
        'p_until': enabled ? until.toUtc().toIso8601String() : DateTime.now().toUtc().toIso8601String(),
        'p_count': enabled ? scheduledCount : 0,
        'p_app_build': pkg.buildNumber,
      });
    } catch (e) {
      if (kDebugMode) debugPrint('[LocalNotificationScheduler] coverage report failed: $e');
    }
  }
}
