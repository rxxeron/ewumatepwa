import 'package:ewumate/core/utils/normalize.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/models/faculty_review.dart';
import '../../../../core/repositories/faculty_reviews_repository.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/widgets/app_feedback.dart';
import 'review_sheet/review_draft.dart';
import 'review_sheet/review_option_picker.dart';
import 'review_sheet/review_preview.dart';
import 'review_sheet/review_rating_section.dart';

/// Opens the review form; resolves to true when a review was sent.
Future<bool?> showSubmitFacultyReviewSheet(
  BuildContext context, {
  required String facultyInitials,
  String? facultyName,
  required String currentSemester,
  FacultyReview? existingReview,
}) =>
    showAppSheet<bool>(
      context,
      builder: (_) => SubmitFacultyReviewSheet(
        facultyInitials: facultyInitials,
        facultyName: facultyName,
        currentSemester: currentSemester,
        existingReview: existingReview,
      ),
    );

/// The review form: course and semester, the rating part
/// ([ReviewRatingSection]), free-text tips, the preview part
/// ([ReviewNotices], [ReviewPreviewCard]) and submit. Values live in one
/// [ReviewDraft].
class SubmitFacultyReviewSheet extends ConsumerStatefulWidget {
  final String facultyInitials;
  final String? facultyName;
  final String currentSemester;
  final FacultyReview? existingReview;

  const SubmitFacultyReviewSheet({
    super.key,
    required this.facultyInitials,
    this.facultyName,
    required this.currentSemester,
    this.existingReview,
  });

  @override
  ConsumerState<SubmitFacultyReviewSheet> createState() => _SubmitFacultyReviewSheetState();
}

class _SubmitFacultyReviewSheetState extends ConsumerState<SubmitFacultyReviewSheet> {
  final _formKey = GlobalKey<FormState>();
  late final ReviewDraft _draft;
  late final TextEditingController _examTips;
  late final TextEditingController _note;
  String? _courseError;
  bool _isSubmitting = false;

  bool get _isEdit => widget.existingReview != null;
  bool get _wasRejected => widget.existingReview?.status == 'rejected';

  @override
  void initState() {
    super.initState();
    _draft = ReviewDraft.from(widget.existingReview, currentSemester: widget.currentSemester);
    _examTips = TextEditingController(text: _draft.examTips)..addListener(() => _draft.examTips = _examTips.text);
    _note = TextEditingController(text: _draft.note)..addListener(() => setState(() => _draft.note = _note.text));
  }

  @override
  void dispose() {
    _examTips.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Fills in the course title and semester code for a review being edited.
  void _resolveNames(List<Map<String, String>>? courses, List<Map<String, dynamic>>? semesters) {
    if (_draft.courseCode != null && _draft.courseName == null && courses != null) {
      for (final c in courses) {
        if (c['code'] == _draft.courseCode && (c['name'] ?? '').isNotEmpty) {
          _draft.courseName = c['name'];
          break;
        }
      }
    }
    if (_draft.semesterCode == null && semesters != null) {
      final title = _draft.semesterTitle.trim().toLowerCase();
      final compact = normSemester(_draft.semesterTitle);
      for (final s in semesters) {
        final t = (s['title'] ?? '').toString().trim().toLowerCase();
        final code = (s['code'] ?? '').toString().trim();
        if ((t == title || normSemester(code) == compact) && code.isNotEmpty) {
          _draft.semesterCode = code;
          break;
        }
      }
    }
  }

  Future<void> _pickCourse(List<Map<String, String>> courses) async {
    final picked = await showReviewOptionPicker(
      context,
      title: 'Select Course',
      subtitle: 'EWU Course Catalog (${courses.length} courses)',
      hint: 'Search by course code or title (e.g. CSE106)...',
      accent: context.ewuColors.accent,
      autofocus: true,
      selectedValue: _draft.courseCode,
      options: [
        for (final c in courses)
          ReviewOption(value: c['code'] ?? '', title: c['name'] ?? '', leadingText: c['code'] ?? ''),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draft
        ..courseCode = picked.value
        ..courseName = picked.title;
      _courseError = null;
    });
  }

  Future<void> _pickSemester(List<Map<String, dynamic>> semesters) async {
    final picked = await showReviewOptionPicker(
      context,
      title: 'Select Semester',
      subtitle: 'Choose semester when you completed the course',
      hint: 'Filter semester (e.g. Summer 2026)...',
      accent: context.ewuColors.warning,
      selectedValue: _draft.semesterCode ?? _draft.semesterTitle,
      options: [
        for (final s in semesters)
          ReviewOption(
            // The code is the value so a search for "spring2026" still finds it.
            value: (s['code'] ?? s['title'] ?? '').toString(),
            title: (s['title'] ?? '').toString(),
            badge: s['is_active'] == true ? 'ACTIVE' : null,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    final hasCode = semesters.any((s) => (s['code'] ?? '').toString() == picked.value && picked.value.isNotEmpty);
    setState(() {
      _draft
        ..semesterTitle = picked.title
        ..semesterCode = hasCode ? picked.value : null;
    });
  }

  Future<void> _submit() async {
    if (!_draft.hasCourse) {
      setState(() => _courseError = 'Please select a course from the dropdown catalog');
      showAppSnackBar(context, 'Please select a course from the catalog.', kind: AppSnackKind.error);
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(facultyReviewsRepositoryProvider);
      final review = _draft.toReview(
        existing: widget.existingReview,
        facultyInitials: widget.facultyInitials,
        facultyName: widget.facultyName,
      );
      if (_isEdit) {
        await repo.resubmitReview(review);
      } else {
        await repo.submitReview(review);
      }
      if (!mounted) return;
      showAppSnackBar(
        context,
        _isEdit
            ? (_wasRejected
                ? 'Revised evaluation resubmitted for moderation!'
                : 'Evaluation updated & resubmitted for review!')
            : 'Evaluation submitted for moderation!',
        kind: AppSnackKind.success,
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Submission error: $e', kind: AppSnackKind.error);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final coursesAsync = ref.watch(allCoursesCatalogProvider);
    final semestersAsync = ref.watch(allSemestersListProvider);
    _resolveNames(coursesAsync.value, semestersAsync.value);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: Column(
        children: [
          _Header(
            title: _isEdit ? (_wasRejected ? 'Edit & Resubmit Evaluation' : 'Edit Evaluation') : 'Rigorous Faculty Review',
            facultyInitials: widget.facultyInitials,
          ),
          Divider(height: 1, color: colors.borderSubtle),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ReviewNotices(existing: widget.existingReview),
                    _PickerField(
                      label: 'Course code & title *',
                      loading: coursesAsync.isLoading,
                      icon: Icons.school_rounded,
                      accent: colors.accent,
                      value: _draft.courseCode,
                      detail: _draft.courseName,
                      placeholder: 'Tap to search & select course (e.g. CSE106)',
                      trailingIcon: Icons.search_rounded,
                      error: _courseError,
                      onTap: _isSubmitting ? null : () => _pickCourse(coursesAsync.value ?? const []),
                    ),
                    _PickerField(
                      label: 'Semester *',
                      loading: semestersAsync.isLoading,
                      icon: Icons.calendar_today_rounded,
                      accent: colors.warning,
                      value: _draft.semesterTitle,
                      placeholder: 'Select semester',
                      trailingIcon: Icons.keyboard_arrow_down_rounded,
                      onTap: _isSubmitting ? null : () => _pickSemester(semestersAsync.value ?? const []),
                    ),
                    const SizedBox(height: 16),
                    ReviewRatingSection(draft: _draft, onChanged: () => setState(() {})),
                    const SizedBox(height: 18),
                    _TextArea(
                      controller: _examTips,
                      lines: 3,
                      color: colors.warning,
                      label: 'Exam Preparation & Survival Advice',
                      hint: 'e.g. Focus on class slides for midterms, practice previous year question banks, '
                          'do chapter 4 and 6 thoroughly...',
                    ),
                    const SizedBox(height: 16),
                    _TextArea(
                      controller: _note,
                      lines: 4,
                      color: colors.accent,
                      label: 'General Review & Feedback Note',
                      hint: 'Share your genuine experience with this faculty to help junior peers choose wisely...',
                    ),
                    const SizedBox(height: 24),
                    ReviewPreviewCard(draft: _draft),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.accent,
                          foregroundColor: colors.bg,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 6,
                          shadowColor: colors.accent.withValues(alpha: 0.4),
                        ),
                        child: _isSubmitting
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: colors.bg),
                              )
                            : Text(
                                _isEdit
                                    ? (_wasRejected ? 'Resubmit Evaluation' : 'Update Evaluation')
                                    : 'Submit Evaluation for Approval',
                                style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String title;
  final String facultyInitials;
  const _Header({required this.title, required this.facultyInitials});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.sora(fontSize: 18, fontWeight: FontWeight.bold, color: colors.textPrimary)),
                const SizedBox(height: 3),
                Row(children: [
                  Text(
                    'For $facultyInitials',
                    style: GoogleFonts.inter(fontSize: 12, color: colors.accent, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.success.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.lock_outline_rounded, size: 11, color: colors.success),
                      const SizedBox(width: 4),
                      Text(
                        '100% Anonymous',
                        style: GoogleFonts.inter(fontSize: 12, color: colors.success, fontWeight: FontWeight.bold),
                      ),
                    ]),
                  ),
                ]),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close_rounded, color: colors.textMuted),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

/// A tappable field that opens a picker (course or semester).
class _PickerField extends StatelessWidget {
  final String label;
  final bool loading;
  final IconData icon;
  final Color accent;
  final String? value;
  final String? detail;
  final String placeholder;
  final IconData trailingIcon;
  final String? error;
  final VoidCallback? onTap;

  const _PickerField({
    required this.label,
    required this.loading,
    required this.icon,
    required this.accent,
    required this.value,
    required this.placeholder,
    required this.trailingIcon,
    required this.onTap,
    this.detail,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final hasValue = value != null && value!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: colors.textSecondary),
              ),
              if (loading)
                SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: accent)),
            ],
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: hasValue ? colors.accentTint : colors.surfaceRaised,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: accent, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasValue ? value! : placeholder,
                          style: GoogleFonts.sora(
                            fontSize: hasValue ? 14 : 13,
                            fontWeight: hasValue ? FontWeight.bold : FontWeight.w500,
                            color: hasValue ? colors.textPrimary : colors.textMuted,
                          ),
                        ),
                        if (hasValue && detail != null && detail!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            detail!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(fontSize: 12, color: colors.textSecondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(trailingIcon, color: hasValue ? accent : colors.textMuted, size: 20),
                ],
              ),
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 4),
              child: Text(error!, style: GoogleFonts.inter(fontSize: 12, color: colors.error)),
            ),
        ],
      ),
    );
  }
}

class _TextArea extends StatelessWidget {
  final TextEditingController controller;
  final int lines;
  final Color color;
  final String label;
  final String hint;

  const _TextArea({
    required this.controller,
    required this.lines,
    required this.color,
    required this.label,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    OutlineInputBorder border(double alpha) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: alpha >= 1 ? color : color.withValues(alpha: alpha)),
        );
    return TextFormField(
      controller: controller,
      maxLines: lines,
      style: GoogleFonts.inter(color: colors.textPrimary, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(color: color, fontSize: 12),
        hintText: hint,
        hintStyle: GoogleFonts.inter(color: colors.borderSubtle, fontSize: 12),
        filled: true,
        fillColor: colors.textPrimary.withValues(alpha: 0.04),
        border: border(0.3),
        enabledBorder: border(0.3),
        focusedBorder: border(1),
      ),
    );
  }
}
