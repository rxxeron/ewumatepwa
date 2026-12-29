import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../core/widgets/ewu_campus.dart';
import '../../../../core/widgets/ewumate_app_bar.dart';
import '../../../../core/widgets/glass_kit.dart';
import '../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../data/faculty_assignment_repository.dart';

final myFacultyReportsProvider = FutureProvider.autoDispose<List<FacultyAssignmentSubmission>>(
    (ref) => ref.watch(facultyAssignmentRepositoryProvider).fetchMySubmissions());

/// What a student sent about who teaches a section, and what became of it.
class MyFacultyReportsScreen extends ConsumerWidget {
  const MyFacultyReportsScreen({super.key});

  static String _day(DateTime d) {
    final now = DateTime.now(), day = d.toLocal();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(day.year, day.month, day.day)).inDays;
    if (days <= 0) return 'Sent today';
    if (days == 1) return 'Sent yesterday';
    return DateFormat(day.year == now.year ? 'd MMMM' : 'd MMM yyyy').format(day);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    Widget message(Widget child) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 60, EwuSpace.lg, EwuSpace.xl),
          children: [child],
        );
    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'My reports', showBack: true),
      body: EwuRefresh(
        onRefresh: () async => ref.invalidate(myFacultyReportsProvider),
        child: ref.watch(myFacultyReportsProvider).when(
              skipLoadingOnRefresh: true,
              loading: () => const EwuLoading(),
              error: (e, _) => message(EwuEmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load your reports',
                subtitle: AuthErrorUtils.getFriendlyMessage(e),
                actionLabel: 'Try again',
                onAction: () => ref.invalidate(myFacultyReportsProvider),
              )),
              data: (reports) => reports.isEmpty
                  ? message(const EwuEmptyState(
                      icon: Icons.inbox_outlined,
                      title: 'Nothing sent yet',
                      subtitle: 'When you tell us who teaches a section, you can follow it here.',
                    ))
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xl),
                      itemCount: reports.length,
                      itemBuilder: (_, i) {
                        final r = reports[i];
                        final (state, color) = switch (r.status) {
                          'APPROVED' => ('Approved', c.success),
                          'REJECTED' => ('Declined', c.error),
                          _ => ('Being checked', c.warning),
                        };
                        // Only a declined report needs a reason.
                        final note = r.status == 'REJECTED' ? (r.adminNotes ?? '').trim() : '';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: EwuSpace.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EwuGroup(
                                children: [
                                  for (final a in r.assignments)
                                    FacultyReportRow(
                                      a,
                                      below: _day(r.createdAt),
                                      trailing: Text(state, style: EwuText.label(color, weight: FontWeight.w500)),
                                    ),
                                ],
                              ),
                              if (note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(4, EwuSpace.xs, 4, 0),
                                  child: Text('$state: $note', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
      ),
    );
  }
}

/// "ICE 217  Section 4, theory / DMZ, D. M. Zaman"
class FacultyReportRow extends StatelessWidget {
  final FacultyAssignmentItem item;

  /// The second line; the teacher when not given.
  final String? below;
  final Widget? trailing;
  const FacultyReportRow(this.item, {super.key, this.below, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final lab = item.sessionType.toLowerCase() == 'lab';
    final initials = item.facultyInitial ?? '', name = item.facultyFullName ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          EwuCourseCode(item.courseCode),
          const SizedBox(width: EwuSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  below == null
                      ? 'Section ${item.sectionNumber}, ${lab ? 'lab' : 'theory'}'
                      : ['Section ${item.sectionNumber}${lab ? ' lab' : ''}', if (initials.isNotEmpty) initials].join(', '),
                  style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3),
                ),
                Text(below ?? [initials, name].where((s) => s.isNotEmpty).join(', '),
                    style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: EwuSpace.xs), trailing!],
        ],
      ),
    );
  }
}
