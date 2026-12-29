import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/models/academic_state.dart';
import '../../../../../core/models/course_section.dart';
import '../../../../../core/repositories/faculty_repository.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/utils/error_utils.dart';
import '../../../../../core/utils/normalize.dart';
import '../../../../../core/widgets/ewu_campus.dart';
import '../../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../../core/widgets/primitives/ewu_surface_card.dart';

/// What this teacher teaches this semester, with days, times and rooms.
class FacultyCoursesTab extends ConsumerWidget {
  final String facultyShortName;
  final AsyncValue<AcademicState?> activeSemesterAsync;
  const FacultyCoursesTab({super.key, required this.facultyShortName, required this.activeSemesterAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (activeSemesterAsync.isLoading && !activeSemesterAsync.hasValue) return const EwuLoading();
    final semester = activeSemesterAsync.value?.currentSemesterCode ?? termOn(DateTime.now());
    return ref.watch(facultySectionsProvider(initials: facultyShortName, semesterCode: semester)).when(
          loading: () => const EwuLoading(),
          error: (e, _) => FacultyTabMessage(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load the courses',
            text: AuthErrorUtils.getFriendlyMessage(e),
          ),
          data: (sections) => sections.isEmpty
              ? FacultyTabMessage(
                  icon: Icons.event_available_outlined,
                  title: 'No classes in ${semesterLabel(semester)}',
                  text: 'We have no class with these initials.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.xl),
                  itemCount: sections.length,
                  separatorBuilder: (_, __) => const SizedBox(height: EwuSpace.sm),
                  itemBuilder: (_, i) => FacultySectionCard(sections[i]),
                ),
        );
  }
}

class FacultySectionCard extends StatelessWidget {
  final CourseSection section;
  const FacultySectionCard(this.section, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    // Two days at the same time and room are one line: "Mon, Wed 8:30 to 10:00".
    final lines = <(String, String), List<String>>{};
    for (final s in section.sessions) {
      final time = [s.startTime, s.endTime].where((t) => t.isNotEmpty).join(' to ');
      lines.putIfAbsent((time, s.room), () => []).add(s.day);
    }
    return EwuSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(section.courseName.isEmpty ? section.code : section.courseName,
              style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
          Text('${section.code}, section ${section.section}', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: EwuSpace.sm),
            Divider(height: 1, color: c.borderSubtle),
          ],
          for (final e in lines.entries)
            Padding(
              padding: const EdgeInsets.only(top: EwuSpace.sm),
              child: Row(
                children: [
                  Expanded(child: Text('${e.value.join(', ')} ${e.key.$1}'.trim(), style: EwuText.body(c.textPrimary))),
                  const SizedBox(width: EwuSpace.sm),
                  Text(e.key.$2, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A tab with nothing to list.
class FacultyTabMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const FacultyTabMessage({super.key, required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 40, EwuSpace.lg, EwuSpace.xl),
        children: [EwuEmptyState(icon: icon, title: title, subtitle: text)],
      );
}
