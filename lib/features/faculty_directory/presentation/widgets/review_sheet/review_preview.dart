import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/models/faculty_review.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import 'review_draft.dart';

/// The preview part of the review form: what readers will see, the
/// anonymity/moderation notice, and (when resubmitting) why it was rejected.
class ReviewNotices extends StatelessWidget {
  final FacultyReview? existing;
  const ReviewNotices({super.key, this.existing});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Notice(
          color: colors.accent,
          icon: Icons.verified_user_rounded,
          text: '100% Anonymous: Your name and student ID are strictly hidden from peers & faculty. '
              'Reviews are moderated to prevent harassment and ensure honest academic guidance.',
        ),
        const SizedBox(height: 14),
        if (existing?.status == 'rejected') ...[
          _Notice(
            color: colors.error,
            icon: Icons.gavel_rounded,
            title: 'Why it was sent back',
            text: existing?.adminRejectionNote?.isNotEmpty == true
                ? existing!.adminRejectionNote!
                : 'Your review was rejected by moderator guidelines. Please make necessary revisions and resubmit.',
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

/// How the review will read once approved, built from the live draft.
class ReviewPreviewCard extends StatelessWidget {
  final ReviewDraft draft;
  const ReviewPreviewCard({super.key, required this.draft});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final note = draft.note.trim();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PREVIEW',
            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w800, color: colors.textMuted, letterSpacing: 1),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${draft.hasCourse ? draft.courseCode : 'No course yet'} · ${draft.semesterTitle}',
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: colors.textPrimary),
                ),
              ),
              Icon(Icons.star_rounded, size: 16, color: colors.warning),
              const SizedBox(width: 3),
              Text(
                draft.overall.toStringAsFixed(1),
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800, color: colors.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${draft.wouldTakeAgain ? 'Would take again' : 'Would not take again'} · ${draft.quizFrequency}',
            style: GoogleFonts.inter(fontSize: 12, color: draft.wouldTakeAgain ? colors.success : colors.error),
          ),
          if (draft.selectedTraits.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              draft.selectedTraits.map((t) => '#$t').join('  '),
              style: GoogleFonts.inter(fontSize: 12, color: colors.accent),
            ),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              note,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 12, color: colors.textSecondary, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String? title;
  final String text;
  const _Notice({required this.color, required this.icon, required this.text, this.title});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final body = Text(
      text,
      style: GoogleFonts.sora(
        fontSize: title == null ? 11 : 12,
        color: title == null ? colors.textSecondary : colors.textPrimary,
        height: 1.4,
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: title == null
          ? Row(children: [Icon(icon, color: color, size: 20), const SizedBox(width: 10), Expanded(child: body)])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icon, color: color, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    title!,
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.5),
                  ),
                ]),
                const SizedBox(height: 6),
                body,
              ],
            ),
    );
  }
}
