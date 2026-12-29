import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/data/data_providers.dart';
import '../../../../core/data/repos/local_writer.dart';
import '../../../../core/models/course_metadata.dart';
import '../../../../core/models/course_section.dart';
import '../../../../core/repositories/academic_data_repository.dart';
import '../../../../core/repositories/auth_repository.dart';
import '../../../../core/repositories/course_repository.dart';
import '../../../../core/repositories/profile_repository.dart';
import '../../../../core/repositories/progress_repository.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/course_utils.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../core/utils/normalize.dart';
import '../../../../features/semester_progress/semester_progress_repository.dart';
import '../../../advising/presentation/widgets/section_tile.dart';
import '../../course_sections.dart';
import '../providers/course_browser_providers.dart';

/// A course that opens to its sections. A tap on a section adds, changes or
/// removes it.
class CourseCard extends ConsumerStatefulWidget {
  final CourseMetadata course;
  const CourseCard({super.key, required this.course});

  @override
  ConsumerState<CourseCard> createState() => _CourseCardState();
}

class _CourseCardState extends ConsumerState<CourseCard> {
  bool _open = false;

  /// The section being saved.
  String? _saving;

  String get _code => widget.course.code;
  bool get _upcoming => ref.read(selectedSemesterScopeProvider) == SemesterScope.upcoming;

  Future<bool> _ask(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  Future<void> _tap(CourseSection section, Map<String, dynamic>? row, String? clash, String semester) async {
    if (_saving != null) return;
    final here = isEnrolledIn(row, section);
    final String done;
    if (here) {
      final yes = await _ask(
        'Remove $_code?',
        _upcoming
            ? 'It leaves your plan for ${semesterLabel(semester)}.'
            : 'It leaves your schedule in this app. Your registration at the university does not change.',
        'Remove',
      );
      if (!yes) return;
      done = '$_code removed';
    } else if (row != null) {
      if (!await _ask('Change to section ${section.section}?', 'You have section ${row['section'] ?? '?'} now.', 'Change')) return;
      done = '$_code is now section ${section.section}';
    } else {
      if (clash != null && !await _ask('Clashes with $clash', 'The classes are at the same time. Add $_code anyway?', 'Add')) return;
      done = '$_code section ${section.section} added';
    }
    final user = ref.read(currentUserProvider);
    if (user == null || !mounted) return;
    setState(() => _saving = section.id);
    String said;
    try {
      _upcoming ? await _plan(user.id, section, here, semester) : await _enroll(user.id, section, row, here, semester);
      HapticFeedback.lightImpact();
      said = done;
    } catch (e) {
      said = AuthErrorUtils.getFriendlyMessage(e);
    }
    ref.invalidate(userEnrollmentsProvider);
    ref.invalidate(userEnrollmentDetailsProvider);
    if (!mounted) return;
    setState(() => _saving = null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(said)));
  }

  /// The running semester: goes through the server's own enrol functions.
  Future<void> _enroll(String uid, CourseSection section, Map<String, dynamic>? row, bool here, String semester) async {
    final repo = ref.read(profileRepositoryProvider);
    final profile = await repo.getProfile(uid);
    if (profile == null) throw Exception('Profile not loaded');
    final sections = profile.enrolledSections;
    if (here) {
      final id = '${row!['section_id'] ?? ''}';
      if (id.isNotEmpty) {
        await repo.dropCourseSection(userId: uid, sectionId: id, semesterCode: semester, currentSections: sections);
      } else {
        // A row without a section id cannot be dropped by it: keep the others.
        final mine = await ref.read(userEnrollmentDetailsProvider.future);
        await ref.read(academicDataRepositoryProvider).setSemesterEnrollments(semester, [
          for (final e in mine)
            if (!CourseUtils.areEquivalent('${e['course_code']}', _code))
              {'course_code': e['course_code'], 'section': e['section'], 'section_id': e['section_id'], 'course_name': e['course_name']},
        ]);
      }
    } else if (row != null) {
      await repo.switchCourseSection(
        userId: uid,
        courseCode: _code,
        semesterCode: semester,
        oldSectionId: '${row['section_id'] ?? ''}',
        newSectionId: section.id,
        newSectionNumber: section.section,
        currentSections: sections,
      );
    } else {
      await repo.enrollCourseSection(
        userId: uid,
        courseCode: _code,
        semesterCode: semester,
        sectionId: section.id,
        sectionNumber: section.section,
        currentSections: sections,
      );
    }
    ref.invalidate(currentSemesterMarksProvider);
    ref.invalidate(semesterProgressDataProvider(semester));
  }

  /// Next semester: plain rows of a plan, saved on the phone and sent later.
  Future<void> _plan(String uid, CourseSection section, bool remove, String semester) async {
    final writer = ref.read(localWriterProvider);
    if (writer == null) throw Exception('Not ready');
    final rows = await ref.read(appDatabaseProvider).getRows('enrollments', semester: normSemester(semester));
    for (final r in rows) {
      if (r['user_id'] == uid && r['status'] == 'upcoming' && CourseUtils.areEquivalent('${r['course_code']}', _code)) {
        await writer.delete('enrollments', '${r['id']}', label: 'Remove $_code from upcoming');
      }
    }
    if (remove) return;
    await writer.upsert('enrollments', {
      'id': const Uuid().v4(),
      'user_id': uid,
      'course_code': _code,
      'semester_code': semester,
      'section': section.section,
      'section_id': section.id,
      'status': 'upcoming',
    }, label: 'Plan $_code section ${section.section}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final mine = ref.watch(userEnrollmentDetailsProvider).value ?? const <Map<String, dynamic>>[];
    final row = enrolledRow(mine, _code);
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.sm),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_code, style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                          Text(widget.course.name, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                        ],
                      ),
                    ),
                    if (row != null) ...[
                      const SizedBox(width: EwuSpace.xs),
                      Text('${row['section'] ?? ''}'.isEmpty ? 'Yours' : 'Section ${row['section']}',
                          style: EwuText.label(c.accent, weight: FontWeight.w500)),
                    ],
                    const SizedBox(width: EwuSpace.xs),
                    Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: c.textSecondary, semanticLabel: _open ? 'Close' : 'Open'),
                  ],
                ),
              ),
            ),
            if (_open) ...[
              Divider(height: 1, indent: 16, endIndent: 16, color: c.borderSubtle),
              _sections(context, mine, row),
              const SizedBox(height: EwuSpace.xs),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sections(BuildContext context, List<Map<String, dynamic>> mine, Map<String, dynamic>? row) {
    final c = context.ewuColors;
    Widget note(String text) =>
        Padding(padding: const EdgeInsets.all(16), child: Text(text, style: EwuText.body(c.textSecondary)));
    final semester = ref.watch(selectedBrowserSemesterCodeProvider).value;
    if (semester == null) return note('Loading sections');
    return ref.watch(courseSectionsProvider(semesterCode: semester, courseCode: _code)).when(
          loading: () => note('Loading sections'),
          error: (e, _) => note(AuthErrorUtils.getFriendlyMessage(e)),
          data: (sections) => sections.isEmpty
              ? note('No sections in ${semesterLabel(semester)}.')
              : Column(
                  children: [
                    for (final s in inNumberOrder(sections))
                      () {
                        final here = isEnrolledIn(row, s);
                        final clash = here ? null : clashingCourse(s, _code, mine);
                        return SectionTile(
                          section: s.section,
                          faculty: sectionTeachers(s),
                          times: sectionTimes(s, _code),
                          seats: SectionSeats.fromCapacity(s.capacity),
                          conflictWith: clash,
                          selected: here,
                          onTap: () => _tap(s, row, clash, semester),
                          trailing: Padding(
                            padding: const EdgeInsets.only(left: EwuSpace.xs),
                            child: _saving == s.id
                                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                                : Icon(here ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                                    color: c.accent,
                                    size: 24,
                                    semanticLabel: here ? 'Remove' : (row == null ? 'Add' : 'Change to this')),
                          ),
                        );
                      }(),
                  ],
                ),
        );
  }
}
