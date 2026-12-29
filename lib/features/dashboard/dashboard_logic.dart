import 'exception_repository.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'package:intl/intl.dart';

import '../../core/utils/time_utils.dart';
import '../../core/utils/course_utils.dart';

/// Represents a single schedule item for display on the dashboard
class ScheduleItem {
  final String courseCode;
  final String courseName;
  final String sessionType; // "Theory" or "Lab"
  final String day;
  final String startTime;
  final String endTime;
  final String room;
  final String faculty;

  final String id;
  final bool isCancelled;
  final bool isMakeup;
  final bool isManual;
  final String? statusLabel;
 
   ScheduleItem({
     required this.id,
     required this.courseCode,
     required this.courseName,
     required this.sessionType,
     required this.day,
     required this.startTime,
     required this.endTime,
     required this.room,
     required this.faculty,
     this.isCancelled = false,
     this.isMakeup = false,
     this.isManual = false,
     this.statusLabel,
   });
 
   ScheduleItem copyWith({String? id, bool? isCancelled, bool? isMakeup, bool? isManual, String? statusLabel}) {
     return ScheduleItem(
       id: id ?? this.id,
       courseCode: courseCode,
       courseName: courseName,
       sessionType: sessionType,
       day: day,
       startTime: startTime,
       endTime: endTime,
       room: room,
       faculty: faculty,
       isCancelled: isCancelled ?? this.isCancelled,
       isMakeup: isMakeup ?? this.isMakeup,
       isManual: isManual ?? this.isManual,
       statusLabel: statusLabel ?? this.statusLabel,
     );
   }
}

class DashboardLogic {
  // Returns:
  // {
  //   'status': 'normal' | 'holiday' | 'chill',
  //   'reason': 'Holiday Name' or 'Quote',
  //   'schedule': [ScheduleItem, ScheduleItem, ...],
  //   'displayDate': 'Friday, Jan 17',
  //   'targetDate': DateTime object
  // }

  static Map<String, dynamic> _buildChillState(String reason, String displayDate, DateTime targetDate) {
    return {
      'status': 'chill',
      'reason': reason,
      'schedule': <ScheduleItem>[],
      'displayDate': displayDate,
      'targetDate': targetDate
    };
  }

  static Map<String, dynamic> processDashboardData(Map<String, dynamic> data, {DateTime? classesEndDate, bool filterPast = true}) {
    final dateRaw = data['date'];
    final DateTime? targetDate = dateRaw is String 
        ? DateTime.tryParse(dateRaw) 
        : dateRaw as DateTime?;
    if (targetDate == null) {
       return _buildChillState('Loading your schedule...', 'Today', DateTime.now());
    }
    final displayDate = _formatDisplayDate(targetDate);

    // 0. Global Cutoff logic is now handled in the Repository per-course
    // to allow hybrid classes (some tracks over, others active).
    
    final List<ScheduleItem> schedule = [];
    final List<Map<String, dynamic>> template = List<Map<String, dynamic>>.from(data['template'] ?? []);
    final List<Map<String, dynamic>> exceptions = List<Map<String, dynamic>>.from(data['exceptions'] ?? []);
    final String status = data['status'] ?? 'normal';
    final String reason = data['reason'] ?? '';
    final String dateStr = DateFormat('yyyy-MM-dd').format(targetDate);
    final String dayName = DateFormat('EEEE').format(targetDate);

    // 1. Process Makeup & Manual Classes (Highest Priority - even on holidays)
    for (var ex in exceptions) {
      final String type = ex['type']?.toString() ?? '';
      if (ex['date'] == dateStr && (type == 'makeup' || type == 'manual')) {
        final startTime = (ex['start_time'] ?? ex['startTime'] ?? 'TBA').toString();
        final endTime = (ex['end_time'] ?? ex['endTime'] ?? 'TBA').toString();
          final String overrideCode = (ex['course_code'] ?? ex['courseCode'] ?? 'Extra').toString();
          final isLabFallback = CourseUtils.isLab(startTime, endTime, overrideCode);
          final backendType = ex['session_type']?.toString() ?? ex['sessionType']?.toString();
          final isManual = type == 'manual';

          schedule.add(ScheduleItem(
            id: ex['id']?.toString() ?? "${type}_${overrideCode}_$dateStr",
            courseCode: overrideCode,
          courseName: (ex['course_name'] ?? ex['courseName'] ?? (type == 'makeup' ? 'Makeup Class' : 'Manual Entry')).toString(),
          sessionType: type == 'makeup' ? 'Makeup' : (backendType ?? (isLabFallback ? 'Lab' : 'Theory')),
          day: dayName,
          startTime: startTime,
          endTime: endTime,
          room: (ex['room'] ?? 'TBA').toString(),
          faculty: (ex['faculty'] ?? ex['faculty_initial'] ?? 'TBA').toString(),
          isMakeup: type == 'makeup',
          isManual: isManual,
          statusLabel: isManual ? 'MANUAL' : (type == 'makeup' ? 'MAKEUP' : 'EXTRA'),
        ));
      }
    }

    // 2. Process Template Classes (Only if NOT a holiday)
    if (status != 'holiday') {
      for (var cls in template) {
        final code = (cls['courseCode'] ?? cls['course_code'] ?? '').toString();
        final sessionType = cls['type']?.toString() ??
            (CourseUtils.isLab((cls['startTime'] ?? cls['start_time'] ?? '').toString(),
                    (cls['endTime'] ?? cls['end_time'] ?? '').toString(), code)
                ? 'Lab'
                : 'Theory');

        // Check for 'cancel' exception (only this session type, unless the
        // cancellation predates session types)
        final cancelEx = exceptions.where((ex) =>
          ex['date'] == dateStr &&
          _compareCode(ex['course_code'] ?? ex['courseCode'], code) &&
          ex['type'] == 'cancel' &&
          ExceptionRepository.cancelCovers(ex, sessionType)
        ).firstOrNull;

        var startTime = (cls['startTime'] ?? cls['start_time'])?.toString() ?? 'TBA';
        var endTime = (cls['endTime'] ?? cls['end_time'])?.toString() ?? 'TBA';
        if ((startTime == 'TBA' || endTime == 'TBA') && cls['time'] != null) {
          final tParts = cls['time'].toString().split('-');
          if (tParts.length >= 2) {
            startTime = tParts[0].trim();
            endTime = tParts[1].trim();
          }
        }

        final rawFaculty = (cls['faculty'] ?? cls['faculty_initial'] ?? cls['facultyInitial'] ?? '').toString().trim();
        final faculty = (rawFaculty.isEmpty || rawFaculty.toUpperCase() == 'NONE' || rawFaculty.toUpperCase() == 'NULL')
            ? 'TBA'
            : rawFaculty;

        if (cancelEx != null) {
          schedule.add(ScheduleItem(
            id: cancelEx['id']?.toString() ?? "template_${code}_$startTime".replaceAll(' ', ''),
            courseCode: code,
            courseName: (cls['courseName'] ?? cls['course_name'])?.toString() ?? '',
            sessionType: sessionType,
            day: dayName,
            startTime: startTime,
            endTime: endTime,
            room: (cls['room'] ?? cls['room_number'])?.toString() ?? 'TBA',
            faculty: faculty,
            isCancelled: true,
            statusLabel: 'CANCELLED',
          ));
        } else {
          final isLabFallback = CourseUtils.isLab(startTime, endTime, code);
          final backendType = cls['type']?.toString();

          schedule.add(ScheduleItem(
            id: "template_${code}_$startTime".replaceAll(' ', ''),
            courseCode: code,
            courseName: (cls['courseName'] ?? cls['course_name'])?.toString() ?? '',
            sessionType: backendType ?? (isLabFallback ? 'Lab' : 'Theory'),
            day: dayName,
            startTime: startTime,
            endTime: endTime,
            room: (cls['room'] ?? cls['room_number'])?.toString() ?? 'TBA',
            faculty: faculty,
          ));
        }
      }
    }

    _sortByTime(schedule);
    final filteredSchedule = filterPast ? _filterPastClasses(schedule, targetDate) : schedule;
    final nextClass = filteredSchedule.where((s) => !s.isCancelled).firstOrNull;

    return {
      'status': status,
      'reason': reason, // Show the proper reason instead of hardcoded info
      'schedule': filteredSchedule,
      'next_class': nextClass,
      'displayDate': displayDate,
      'targetDate': targetDate
    };
  }

  static String _formatDisplayDate(DateTime date) {
    return DateFormat('EEEE, MMM d').format(date);
  }

  static bool _compareCode(dynamic code1, String code2) {
    final c1 = normCourse(code1?.toString());
    final c2 = normCourse(code2);
    return c1 == c2;
  }

  static void _sortByTime(List<ScheduleItem> list) {
    list.sort((a, b) => TimeUtils.parseTime(a.startTime).compareTo(TimeUtils.parseTime(b.startTime)));
  }

  static List<ScheduleItem> _filterPastClasses(List<ScheduleItem> list, DateTime targetDate) {
    final now = DateTime.now();
    final bool isToday = targetDate.year == now.year && targetDate.month == now.month && targetDate.day == now.day;
    if (!isToday) return list;

    final currentTimeVal = now.hour * 60 + now.minute;
    return list.where((s) => TimeUtils.parseTime(s.endTime) > currentTimeVal).toList();
  }
}
