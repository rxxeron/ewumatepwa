import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/models/faculty_review.dart';
import '../../../../../core/repositories/faculty_reviews_repository.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/utils/error_utils.dart';
import '../../../../../core/utils/normalize.dart';
import '../../../../../core/widgets/ewu_campus.dart';
import '../../../../../core/widgets/primitives/ewu_chips.dart';
import '../../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../../core/widgets/primitives/ewu_surface_card.dart';
import 'faculty_courses_tab.dart' show FacultyTabMessage;

/// Approved reviews of a teacher.
final facultyApprovedReviewsProvider = FutureProvider.family<List<FacultyReview>, String>(
    (ref, initials) => ref.watch(facultyReviewsRepositoryProvider).getApprovedReviews(initials));

/// The student's own reviews of that teacher, in any state.
final facultyMyReviewsProvider = FutureProvider.family<List<FacultyReview>, String>(
    (ref, initials) => ref.watch(facultyReviewsRepositoryProvider).getUserReviewsForFaculty(initials));

/// What students say: the averages, then each review.
class FacultyReviewsTab extends ConsumerStatefulWidget {
  final String initials;
  final ValueChanged<FacultyReview> onEdit;
  const FacultyReviewsTab({super.key, required this.initials, required this.onEdit});

  @override
  ConsumerState<FacultyReviewsTab> createState() => _FacultyReviewsTabState();
}

class _FacultyReviewsTabState extends ConsumerState<FacultyReviewsTab> {
  static const _all = 'All';
  String _course = _all;

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(facultyMyReviewsProvider(widget.initials)).value ?? const <FacultyReview>[];
    return EwuRefresh(
      onRefresh: () async {
        ref.invalidate(facultyApprovedReviewsProvider(widget.initials));
        ref.invalidate(facultyMyReviewsProvider(widget.initials));
      },
      child: ref.watch(facultyApprovedReviewsProvider(widget.initials)).when(
            loading: () => const EwuLoading(),
            error: (e, _) => FacultyTabMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Could not load the reviews',
              text: AuthErrorUtils.getFriendlyMessage(e),
            ),
            data: (reviews) {
              if (reviews.isEmpty && mine.isEmpty) {
                return const FacultyTabMessage(
                  icon: Icons.rate_review_outlined,
                  title: 'No reviews yet',
                  text: 'Took a course with them? Yours can be the first.',
                );
              }
              final courses = {for (final r in reviews) r.courseCode}.toList()..sort();
              final selected = courses.contains(_course) ? _course : _all;
              final shown = [for (final r in reviews) if (selected == _all || r.courseCode == selected) r];
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.xl),
                children: [
                  if (shown.isNotEmpty) FacultyScoreCard(shown),
                  for (final r in mine) _MyReview(r, onEdit: () => widget.onEdit(r)),
                  if (courses.length > 1) ...[
                    const SizedBox(height: EwuSpace.sm),
                    EwuChips<String>(
                      padding: EdgeInsets.zero,
                      items: {_all: 'All courses', for (final c in courses) c: c},
                      selected: selected,
                      onSelected: (c) => setState(() => _course = c),
                    ),
                  ],
                  for (final r in shown) FacultyReviewCard(r, key: ValueKey(r.id)),
                ],
              );
            },
          ),
    );
  }
}

/// The averages of a set of reviews.
class FacultyScoreCard extends StatelessWidget {
  final List<FacultyReview> reviews;
  const FacultyScoreCard(this.reviews, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    double avg(double Function(FacultyReview) of) => reviews.map(of).reduce((a, b) => a + b) / reviews.length;
    final again = (reviews.where((r) => r.wouldTakeAgain).length / reviews.length * 100).round();
    return EwuSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: avg((r) => r.averageRating).toStringAsFixed(1),
              style: EwuText.display(c.textPrimary, tabular: true).copyWith(fontSize: 40),
              children: [
                TextSpan(
                  text: '  from ${reviews.length} ${reviews.length == 1 ? 'student' : 'students'}',
                  style: EwuText.body(c.textSecondary),
                ),
              ],
            ),
          ),
          Text('$again% would take them again', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
          const SizedBox(height: EwuSpace.sm),
          for (final (name, value) in [
            ('Clear', avg((r) => r.clarityRating)),
            ('Fair', avg((r) => r.gradingFairness)),
            ('Exams match', avg((r) => r.examAlignment)),
            ('Reachable', avg((r) => r.officeHoursAccessibility)),
            ('Attendance', avg((r) => r.attendanceStrictness)),
          ])
            Padding(
              padding: const EdgeInsets.only(top: EwuSpace.xs),
              child: Row(
                children: [
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(96),
                    child: Text(name, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (value / 5).clamp(0, 1),
                        minHeight: 7,
                        color: c.accent,
                        backgroundColor: c.surfaceRaised,
                      ),
                    ),
                  ),
                  const SizedBox(width: EwuSpace.sm),
                  Text(value.toStringAsFixed(1), style: EwuText.label(c.textPrimary, tabular: true)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The student's own review: where it is, and why when it came back.
class _MyReview extends StatelessWidget {
  final FacultyReview review;
  final VoidCallback onEdit;
  const _MyReview(this.review, {required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final (state, color) = switch (review.status) {
      'approved' => ('Published', c.success),
      'rejected' => ('Sent back', c.error),
      _ => ('Being checked', c.warning),
    };
    final note = review.adminRejectionNote ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: EwuSpace.sm),
      child: EwuGroup(
        children: [
          EwuRow(
            title: 'Your review',
            subtitle: [
              '${review.courseCode}, ${semesterLabel(review.semester)}',
              if (review.status == 'rejected') note.isEmpty ? 'Please change it and send it again.' : note,
            ].join('\n'),
            onTap: onEdit,
            trailing: Text(state, style: EwuText.label(color, weight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}

/// One review: the advice first, the details behind a tap.
class FacultyReviewCard extends StatefulWidget {
  final FacultyReview review;
  const FacultyReviewCard(this.review, {super.key});

  @override
  State<FacultyReviewCard> createState() => _FacultyReviewCardState();
}

class _FacultyReviewCardState extends State<FacultyReviewCard> {
  bool _open = false;

  static String _words(String s) {
    final t = s.replaceAll('_', ' ').trim();
    return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final r = widget.review;
    final tips = (r.examPrepTips ?? '').trim(), note = (r.reviewNote ?? '').trim();
    final lead = tips.isNotEmpty ? tips : note;
    return Padding(
      padding: const EdgeInsets.only(top: EwuSpace.sm),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lead.isNotEmpty ? lead : (r.wouldTakeAgain ? 'Would take them again' : 'Would not take them again'),
                  style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.35),
                ),
                if (tips.isNotEmpty && note.isNotEmpty) ...[
                  const SizedBox(height: EwuSpace.xxs),
                  Text(note, style: EwuText.body(c.textPrimary)),
                ],
                const SizedBox(height: EwuSpace.xxs),
                Row(
                  children: [
                    Expanded(
                      child: Text('${r.courseCode}, ${semesterLabel(r.semester)}',
                          style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                    ),
                    Icon(Icons.star_rounded, size: 16, color: c.textSecondary),
                    const SizedBox(width: 2),
                    Text(r.averageRating.toStringAsFixed(1), style: EwuText.label(c.textPrimary)),
                    Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        size: 20, color: c.textMuted, semanticLabel: _open ? 'Hide details' : 'Show details'),
                  ],
                ),
                if (_open) ...[
                  const SizedBox(height: EwuSpace.sm),
                  Divider(height: 1, color: c.borderSubtle),
                  for (final (name, value) in [
                    ('Clear', r.clarityRating.toStringAsFixed(1)),
                    ('Fair', r.gradingFairness.toStringAsFixed(1)),
                    ('Exams match', r.examAlignment.toStringAsFixed(1)),
                    ('Reachable', r.officeHoursAccessibility.toStringAsFixed(1)),
                    ('Attendance', r.attendanceStrictness.toStringAsFixed(1)),
                    ('Class', _words(r.deliveryType)),
                    ('Workload', _words(r.workloadLevel)),
                    ('Teaching', _words(r.slideReliance)),
                    ('Quizzes', _words(r.quizFrequency)),
                    if ((r.gradeReceived ?? '').isNotEmpty) ('Their grade', r.gradeReceived!),
                    ('Take again', r.wouldTakeAgain ? 'Yes' : 'No'),
                    if (r.traits.isNotEmpty) ('Known for', r.traits.join(', ')),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: EwuSpace.xs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: MediaQuery.textScalerOf(context).scale(96),
                            child: Text(name, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                          ),
                          Expanded(child: Text(value, style: EwuText.label(c.textPrimary, weight: FontWeight.w500))),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
