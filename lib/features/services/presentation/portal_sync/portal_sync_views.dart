import 'package:flutter/material.dart';

import '../../../../core/services/portal_service.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/course_utils.dart';
import '../../../../core/utils/normalize.dart';
import '../../../../core/widgets/ewu_campus.dart';
import '../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../core/widgets/primitives/ewu_form.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../../core/widgets/primitives/ewu_stats.dart';

/// Signs in to the portal: semester, ID and password.
class PortalSyncStartView extends StatefulWidget {
  final TextEditingController studentId;
  final TextEditingController password;
  final String? problem;
  final List<Map<String, dynamic>> semesters;
  final Map<String, dynamic>? semester;
  final ValueChanged<Map<String, dynamic>> onSemester;

  /// Null where the phone has no safe place for a password (the web).
  final bool? remember;
  final ValueChanged<bool> onRemember;
  final VoidCallback onStart;
  const PortalSyncStartView({
    super.key,
    required this.studentId,
    required this.password,
    required this.problem,
    required this.semesters,
    required this.semester,
    required this.onSemester,
    required this.remember,
    required this.onRemember,
    required this.onStart,
  });

  @override
  State<PortalSyncStartView> createState() => _PortalSyncStartViewState();
}

class _PortalSyncStartViewState extends State<PortalSyncStartView> {
  bool _visible = false;

  static String _code(Map<String, dynamic> s) => '${s['code'] ?? s['title']}';

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return EwuFormPage(
      title: 'Portal Sync',
      bottom: [EwuPillButton(label: 'Fetch and preview', height: 52, onPressed: widget.onStart)],
      children: [
        const SizedBox(height: EwuSpace.lg),
        Icon(Icons.cloud_sync_outlined, size: 48, color: c.accent),
        const SizedBox(height: EwuSpace.sm),
        Text('Connect your EWU portal', textAlign: TextAlign.center, style: EwuText.display(c.textPrimary)),
        const SizedBox(height: EwuSpace.xs),
        Text('Brings in your timetable, teachers and grades.',
            textAlign: TextAlign.center, style: EwuText.body(c.textSecondary)),
        const SizedBox(height: EwuSpace.lg),
        if (widget.problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: EwuSpace.md),
            child: Semantics(
              liveRegion: true,
              child: Text(widget.problem!, style: EwuText.body(c.error, weight: FontWeight.w500)),
            ),
          ),
        EwuSelect<String>(
          label: 'Semester',
          hint: 'Choose',
          value: widget.semester == null ? null : _code(widget.semester!),
          items: {for (final s in widget.semesters) _code(s): '${s['title'] ?? s['code']}'},
          onChanged: (code) => widget.onSemester(widget.semesters.firstWhere((s) => _code(s) == code)),
        ),
        EwuField(
          label: 'Student ID',
          controller: widget.studentId,
          hint: '2025-1-50-000',
          keyboardType: TextInputType.datetime,
          action: TextInputAction.next,
        ),
        EwuField(
          label: 'Portal password',
          controller: widget.password,
          hint: 'Enter your password',
          obscure: !_visible,
          suffix: EwuPasswordEye(visible: _visible, onTap: () => setState(() => _visible = !_visible)),
          action: TextInputAction.done,
          onSubmitted: (_) => widget.onStart(),
        ),
        if (widget.remember != null)
          EwuGroup(
            children: [
              EwuRow(
                title: 'Remember on this phone',
                subtitle: 'Kept only in this phone\u2019s secure storage',
                onTap: () => widget.onRemember(!widget.remember!),
                trailing: Switch(value: widget.remember!, onChanged: widget.onRemember),
              ),
            ],
          ),
      ],
    );
  }
}

/// The campus while the portal is read or the courses are saved.
class PortalSyncBusyView extends StatelessWidget {
  final String title;
  final String text;

  /// 0 to 1, or null when it cannot be known.
  final double? progress;
  const PortalSyncBusyView({super.key, required this.title, required this.text, this.progress});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(EwuSpace.xl, 0, EwuSpace.xl, 100),
        child: Column(
          children: [
            const EwuCampus(width: 300),
            const SizedBox(height: EwuSpace.md),
            Semantics(liveRegion: true, child: Text(title, textAlign: TextAlign.center, style: EwuText.title(c.textPrimary))),
            const SizedBox(height: EwuSpace.xs),
            Text(text, textAlign: TextAlign.center, style: EwuText.body(c.textSecondary)),
            const SizedBox(height: EwuSpace.md),
            SizedBox(
              width: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 7,
                  value: progress ?? (MediaQuery.disableAnimationsOf(context) ? 0.4 : null),
                  color: c.accent,
                  backgroundColor: c.surfaceRaised,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Mon Wed" for the days of a course's classes.
String portalDays(PortalEnrolledCourse course) {
  const order = ['Saturday', 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
  final days = {for (final s in course.sessions) s.day.trim()}.where((d) => d.isNotEmpty).toList()
    ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  return days.map((d) => d.length > 3 ? d.substring(0, 3) : d).join(' ');
}

/// The grade sheet by semester, newest first; courses in code order.
List<({String semester, List<Map<String, dynamic>> courses})> gradesBySemester(List<Map<String, dynamic>> grades) {
  final by = <String, List<Map<String, dynamic>>>{};
  for (final g in grades) {
    by.putIfAbsent(normSemester('${g['semester_code'] ?? ''}'), () => []).add(g);
  }
  final codes = by.keys.toList()..sort((a, b) => (semesterOrder(b) ?? 0).compareTo(semesterOrder(a) ?? 0));
  return [
    for (final s in codes)
      (
        semester: s.isEmpty ? 'Other courses' : semesterLabel(s),
        courses: by[s]!..sort((a, b) => '${a['course_code']}'.compareTo('${b['course_code']}')),
      ),
  ];
}

/// "3 credits" for 3.0 and "1.5 credits" for 1.5.
String _credits(Object? raw) {
  final n = num.tryParse('$raw');
  if (n == null || n <= 0) return '';
  return '${n == n.roundToDouble() ? n.toInt() : n} ${n == 1 ? 'credit' : 'credits'}';
}

/// What was found, to look over before it is saved.
class PortalSyncPreviewView extends StatelessWidget {
  final PortalSyncResult result;

  /// The finished courses on the portal's grade sheet.
  final List<Map<String, dynamic>> grades;
  final bool timetable;
  final ValueChanged<bool> onTimetable;
  final bool history;
  final ValueChanged<bool> onHistory;
  final String? problem;
  final VoidCallback onSave;
  final VoidCallback onBack;
  const PortalSyncPreviewView({
    super.key,
    required this.result,
    required this.grades,
    required this.timetable,
    required this.onTimetable,
    required this.history,
    required this.onHistory,
    required this.onSave,
    required this.onBack,
    this.problem,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final courses = result.enrolledCourses;
    final hasCourses = courses.any((e) => !e.isInactive);
    final saves = (timetable && hasCourses) || (history && grades.isNotEmpty);
    return EwuFormPage(
      title: 'Portal Sync',
      onBack: onBack,
      bottom: [
        EwuPillButton(label: 'Save to my app', height: 52, onPressed: saves ? onSave : null),
        const SizedBox(height: EwuSpace.sm),
        EwuPillButton(label: 'Back', height: 52, variant: EwuButtonVariant.secondary, onPressed: onBack),
      ],
      children: [
        Text(
          courses.isEmpty
              ? 'No courses in ${result.activeSemesterName}'
              : 'We found ${courses.length} ${courses.length == 1 ? 'course' : 'courses'}',
          style: EwuText.display(c.textPrimary),
        ),
        const SizedBox(height: EwuSpace.xxs),
        Text(
          courses.isEmpty ? 'The portal lists none for this semester yet.' : '${result.activeSemesterName}. Check them before we save.',
          style: EwuText.body(c.textSecondary),
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: EwuSpace.sm),
            child: Semantics(liveRegion: true, child: Text(problem!, style: EwuText.body(c.error, weight: FontWeight.w500))),
          ),
        const SizedBox(height: EwuSpace.md),
        if (courses.isNotEmpty)
          EwuGroup(
            margin: const EdgeInsets.only(bottom: EwuSpace.sm),
            children: [
              for (final e in courses)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      EwuCourseCode(e.courseCode),
                      const SizedBox(width: EwuSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              CourseUtils.getCourseTitle(e.courseCode).isEmpty
                                  ? e.courseCode
                                  : CourseUtils.getCourseTitle(e.courseCode),
                              style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3),
                            ),
                            Text(
                              [
                                'Section ${e.section}',
                                if (!e.isInactive) e.facultyInitial.isEmpty || e.facultyInitial == 'TBA' ? 'teacher not announced' : e.facultyInitial,
                                if (!e.isInactive && portalDays(e).isNotEmpty) portalDays(e),
                              ].join(', '),
                              style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                      if (e.isInactive)
                        Text(e.isWithdrawn ? 'Withdrawn' : 'Dropped', style: EwuText.label(c.error, weight: FontWeight.w500)),
                    ],
                  ),
                ),
            ],
          ),
        EwuGroup(
          children: [
            if (hasCourses)
              EwuRow(
                title: 'Timetable and teachers',
                subtitle: 'Sections, rooms and times',
                onTap: () => onTimetable(!timetable),
                trailing: Switch(value: timetable, onChanged: onTimetable),
              ),
            EwuRow(
              title: 'Past courses and grades',
              subtitle: grades.isEmpty
                  ? 'None on the portal yet'
                  : '${grades.length} finished ${grades.length == 1 ? 'course' : 'courses'}',
              onTap: grades.isEmpty ? null : () => onHistory(!history),
              trailing: Switch(value: history && grades.isNotEmpty, onChanged: grades.isEmpty ? null : onHistory),
            ),
          ],
        ),
        if (history)
          for (final s in gradesBySemester(grades)) ...[
            EwuHeading(s.semester, side: '${s.courses.length} ${s.courses.length == 1 ? 'course' : 'courses'}'),
            EwuGroup(
              children: [
                for (final g in s.courses) _GradeRow(g),
              ],
            ),
          ],
      ],
    );
  }
}

/// One finished course: its code, name, credits and grade.
class _GradeRow extends StatelessWidget {
  final Map<String, dynamic> course;
  const _GradeRow(this.course);

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final code = '${course['course_code'] ?? ''}';
    final title = CourseUtils.getCourseTitle(code);
    final credits = _credits(course['credits']);
    final grade = '${course['grade'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          EwuCourseCode(code),
          const SizedBox(width: EwuSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title.isEmpty ? code : title,
                    style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                if (credits.isNotEmpty) Text(credits, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
              ],
            ),
          ),
          const SizedBox(width: EwuSpace.sm),
          Text(grade.isEmpty ? 'No grade' : grade, style: EwuText.headline(c.textPrimary)),
        ],
      ),
    );
  }
}

/// All saved.
class PortalSyncDoneView extends StatelessWidget {
  /// Null for what was not saved.
  final int? courses;
  final int? grades;
  final bool firstTime;
  final VoidCallback onHome;
  final VoidCallback onAgain;
  const PortalSyncDoneView({
    super.key,
    required this.courses,
    required this.grades,
    required this.onHome,
    required this.onAgain,
    this.firstTime = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final n = courses ?? 0, g = grades ?? 0;
    final what = [
      if (n > 0) '$n ${n == 1 ? 'course' : 'courses'} with teachers',
      if (g > 0) '$g past ${g == 1 ? 'grade' : 'grades'}',
    ];
    return EwuFormPage(
      title: 'Portal Sync',
      onBack: onHome,
      alignment: CrossAxisAlignment.center,
      bottom: [
        SizedBox(width: double.infinity, child: EwuPillButton(label: 'Go to Home', height: 52, onPressed: onHome)),
        const SizedBox(height: EwuSpace.sm),
        SizedBox(
          width: double.infinity,
          child: EwuPillButton(label: 'Sync again', height: 52, variant: EwuButtonVariant.secondary, onPressed: onAgain),
        ),
      ],
      children: [
        const SizedBox(height: 130),
        Icon(Icons.done_all_rounded, size: 64, color: c.success),
        const SizedBox(height: EwuSpace.md),
        Text(firstTime ? 'You are all set' : 'You are up to date', textAlign: TextAlign.center, style: EwuText.display(c.textPrimary)),
        const SizedBox(height: EwuSpace.xs),
        Text(
          what.isEmpty ? 'Everything is saved.' : '${what.join(' and ')} ${what.length == 1 && (n == 1 || g == 1) ? 'is' : 'are'} saved.',
          textAlign: TextAlign.center,
          style: EwuText.body(c.textSecondary),
        ),
      ],
    );
  }
}
