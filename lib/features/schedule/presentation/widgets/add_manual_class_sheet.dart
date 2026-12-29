import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../core/widgets/primitives/ewu_form.dart';
import '../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../dashboard/exception_repository.dart';

/// Adds one class on one day: an extra class, or the makeup of a cancelled one.
class AddManualClassSheet extends StatefulWidget {
  final List<Map<String, String>> enrolledCourses;

  /// The course of the cancelled class; its own courses to choose from otherwise.
  final String? originalCancelCode;

  /// The class to cancel together with saving the makeup.
  final String? originalCancelDateStr;

  /// The cancellation that was waiting for this makeup.
  final String? resolveExceptionId;

  /// Theory or lab, so only that class of the day is cancelled.
  final String? sessionType;

  /// How long the class is.
  final int minutes;
  final ExceptionRepository exceptionRepo;
  final Future<void> Function() onSaved;

  const AddManualClassSheet({
    super.key,
    required this.enrolledCourses,
    this.originalCancelCode,
    this.originalCancelDateStr,
    this.resolveExceptionId,
    this.sessionType,
    this.minutes = 90,
    required this.exceptionRepo,
    required this.onSaved,
  });

  @override
  State<AddManualClassSheet> createState() => _AddManualClassSheetState();
}

class _AddManualClassSheetState extends State<AddManualClassSheet> {
  late String? _course = widget.originalCancelCode;
  late final _room = TextEditingController(text: _meta(_course)['room']);
  DateTime? _day;
  TimeOfDay? _start;
  bool _saving = false;
  String? _problem;

  bool get _makeup => widget.originalCancelCode != null;

  Map<String, String> _meta(String? code) =>
      widget.enrolledCourses.where((c) => c['code'] == code).firstOrNull ?? const {};

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  /// "10:10 AM", the form classes are stored in.
  static String _text(int minutes) => DateFormat('h:mm a').format(DateTime(2000, 1, 1, 0, minutes));

  int get _from => _start!.hour * 60 + _start!.minute;

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 120)),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _pickStart() async {
    final picked =
        await showTimePicker(context: context, initialTime: _start ?? const TimeOfDay(hour: 10, minute: 10));
    if (picked != null && mounted) setState(() => _start = picked);
  }

  Future<void> _save() async {
    final code = _course, day = _day;
    final missing = code == null
        ? 'Choose the course.'
        : day == null
            ? 'Choose the date.'
            : _start == null
                ? 'Choose when it starts.'
                : null;
    if (missing != null) return setState(() => _problem = missing);
    setState(() {
      _saving = true;
      _problem = null;
    });
    final meta = _meta(code), repo = widget.exceptionRepo;
    final date = DateFormat('yyyy-MM-dd').format(day!);
    final name = meta['name'] ?? '', faculty = meta['faculty'] ?? '';
    final from = _text(_from), to = _text(_from + widget.minutes), room = _room.text.trim();
    try {
      if (_makeup) {
        // The makeup first: if that fails, the class is not lost.
        await repo.addMakeupClass(
            date: date, courseCode: code!, courseName: name, startTime: from, endTime: to, room: room, faculty: faculty);
        if (widget.originalCancelDateStr != null) {
          await repo.addCancellation(widget.originalCancelDateStr!, code, sessionType: widget.sessionType);
        } else if (widget.resolveExceptionId != null) {
          await repo.resolvePendingMakeup(widget.resolveExceptionId!, sessionType: widget.sessionType);
        }
      } else {
        await repo.addManualClass(
            date: date, courseCode: code!, courseName: name, startTime: from, endTime: to, room: room, faculty: faculty);
      }
      await widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _problem = AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    const side = EdgeInsets.symmetric(horizontal: EwuSpace.lg);
    final name = _meta(_course)['name'] ?? '';
    if (!_makeup && widget.enrolledCourses.isEmpty) {
      return const SingleChildScrollView(
        padding: EdgeInsets.all(EwuSpace.lg),
        child: EwuEmptyState(
          icon: Icons.menu_book_outlined,
          title: 'No courses this semester',
          subtitle: 'Add your courses with Portal Sync or the Course Browser. Then you can add an extra class here.',
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, EwuSpace.xs, 0, EwuSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: side, child: Text(_makeup ? 'Set a makeup class' : 'Add a class', style: EwuText.title(c.textPrimary))),
          const SizedBox(height: EwuSpace.xxs),
          Padding(
            padding: side,
            child: Text(
              _makeup ? (name.isEmpty || name == 'Course' ? _course! : '$name, $_course') : 'For a makeup or extra class, on one day only',
              style: EwuText.body(c.textSecondary),
            ),
          ),
          const SizedBox(height: EwuSpace.md),
          if (!_makeup) ...[
            EwuCoursePicker(
              padding: side,
              codes: [for (final e in widget.enrolledCourses) e['code']!],
              selected: _course,
              onSelected: (v) => setState(() {
                _course = v;
                _problem = null;
                _room.text = _meta(v)['room'] ?? '';
              }),
            ),
            const SizedBox(height: EwuSpace.md),
          ],
          Padding(
            padding: side,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EwuTapField(
                  label: 'Date',
                  value: _day == null ? null : DateFormat('EEEE, d MMMM').format(_day!),
                  hint: 'Choose',
                  onTap: _pickDay,
                ),
                EwuFieldPair(
                  EwuTapField(label: 'Starts', value: _start == null ? null : _text(_from), hint: 'Choose', onTap: _pickStart),
                  EwuField(label: 'Room', controller: _room, hint: 'For example 534', action: TextInputAction.done),
                ),
                if (_start != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: EwuSpace.sm),
                    child: Text('Ends at ${_text(_from + widget.minutes)}.',
                        style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ),
                if (_problem != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: EwuSpace.sm),
                    child: Semantics(liveRegion: true, child: Text(_problem!, style: EwuText.label(c.error, weight: FontWeight.w500))),
                  ),
                EwuPillButton(
                  label: _makeup ? 'Save makeup' : 'Add class',
                  height: 52,
                  isLoading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
