import '../../core/models/course_section.dart';
import '../../core/utils/course_utils.dart';
import '../advising/presentation/widgets/sniper/sniper_combinations.dart';

String _slot(CourseSession s) => '${s.day} ${s.startTime}-${s.endTime}';

bool _isLab(CourseSession s, String code) =>
    s.type.isEmpty ? CourseUtils.isLab(s.startTime, s.endTime, code) : s.type.toLowerCase() == 'lab';

/// "Mon, Wed 10:10 to 11:40 AM", and the lab on its own line.
List<String> sectionTimes(CourseSection section, String code) {
  final theory = [for (final s in section.sessions) if (!_isLab(s, code)) _slot(s)];
  final lab = [for (final s in section.sessions) if (_isLab(s, code)) _slot(s)];
  return [
    if (theory.isNotEmpty || lab.isEmpty) friendlyTiming(theory.join(', ')),
    if (lab.isNotEmpty) 'Lab: ${friendlyTiming(lab.join(', '))}',
  ];
}

/// The initials of everyone who teaches this section.
String sectionTeachers(CourseSection section) {
  final names = {
    if (section.facultyInitials.isNotEmpty) section.facultyInitials,
    for (final s in section.sessions) if (s.faculty.isNotEmpty) s.faculty,
  }..removeWhere((n) => n.toUpperCase() == 'TBA' || n.toUpperCase() == 'NONE');
  return names.isEmpty ? 'TBA' : names.join(', ');
}

/// The student's row for [code] among [mine], or null.
Map<String, dynamic>? enrolledRow(List<Map<String, dynamic>> mine, String code) =>
    mine.where((e) => CourseUtils.areEquivalent('${e['course_code']}', code)).firstOrNull;

/// Whether [row] is this very section. The id decides; the number is for rows
/// saved without one.
bool isEnrolledIn(Map<String, dynamic>? row, CourseSection section) {
  if (row == null) return false;
  final id = '${row['section_id'] ?? ''}';
  if (id.isNotEmpty) return id == section.id;
  return '${row['section'] ?? ''}'.trim() == section.section.trim();
}

/// The course of the student whose classes overlap with [section], or null.
String? clashingCourse(CourseSection section, String code, List<Map<String, dynamic>> mine) {
  final wanted = section.sessions.map(_slot).join(', ');
  for (final e in mine) {
    if (CourseUtils.areEquivalent('${e['course_code']}', code)) continue;
    if (hasScheduleClash([{'timing': '${e['timing'] ?? ''}'}, {'timing': wanted}])) return '${e['course_code']}';
  }
  return null;
}

/// Sections 1, 2, 10, not 1, 10, 2.
List<CourseSection> inNumberOrder(List<CourseSection> sections) => [...sections]..sort((a, b) {
    final x = int.tryParse(a.section), y = int.tryParse(b.section);
    return x != null && y != null ? x.compareTo(y) : a.section.compareTo(b.section);
  });
