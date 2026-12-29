import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/models/task.dart';
import '../../../../core/providers/academic_providers.dart';
import '../../../../core/repositories/auth_repository.dart';
import '../../../../core/repositories/task_repository.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/primitives/ewu_chips.dart';
import '../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../core/widgets/primitives/ewu_form.dart';
import '../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../course_browser/presentation/providers/course_browser_providers.dart';

/// Opens the sheet to add a task, or to change [task]. True once saved.
Future<bool?> showTaskSheet(BuildContext context, {Task? task}) =>
    showAppSheet<bool>(context, builder: (_) => AddTaskBottomSheet(existingTask: task));

class AddTaskBottomSheet extends ConsumerStatefulWidget {
  final Task? existingTask;
  const AddTaskBottomSheet({super.key, this.existingTask});

  @override
  ConsumerState<AddTaskBottomSheet> createState() => _AddTaskBottomSheetState();
}

class _AddTaskBottomSheetState extends ConsumerState<AddTaskBottomSheet> {
  static const _none = 'No course';

  /// The stored type to the name shown.
  static const _types = {
    'Quiz': 'Quiz',
    'Short Quiz': 'Short quiz',
    'Assignment': 'Assignment',
    'Lab Report': 'Lab report',
    'Project': 'Project',
    'Term Paper': 'Term paper',
    'Mid Exam': 'Mid exam',
    'Final Exam': 'Final exam',
    'Others': 'Other',
  };

  late final Task? _task = widget.existingTask;
  late final _title = TextEditingController(text: _task?.title);
  late String? _course = _task?.courseCode;
  late String? _type = _task?.type;
  DateTime? _day;
  // A task without a time is due at the end of its day, not at its start.
  TimeOfDay _time = const TimeOfDay(hour: 23, minute: 59);
  bool _saving = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final due = _task?.dueDate?.toLocal();
    if (due != null) {
      _day = DateTime(due.year, due.month, due.day);
      _time = TimeOfDay.fromDateTime(due);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final day = _day;
    final missing = _type == null
        ? 'Choose what it is.'
        : day == null
            ? 'Choose the date.'
            : null;
    if (missing != null) return setState(() => _problem = missing);
    final user = ref.read(currentUserProvider);
    if (user == null) return setState(() => _problem = 'Please sign in again.');
    setState(() {
      _saving = true;
      _problem = null;
    });
    final typed = _title.text.trim();
    final title = typed.isNotEmpty ? typed : [_types[_type] ?? _type!, if (_course != null) _course!].join(', ');
    final due = DateTime(day!.year, day.month, day.day, _time.hour, _time.minute).toUtc();
    final semester = ref.read(currentSemesterCodeProvider).value;
    final old = _task;
    try {
      final repo = ref.read(taskRepositoryProvider);
      if (old != null) {
        await repo.updateTask(
          user.id,
          old.copyWith(title: title, courseCode: _course, type: _type, dueDate: due, semesterCode: old.semesterCode ?? semester),
        );
      } else {
        await repo.createTask(
          user.id,
          Task(
            id: const Uuid().v4(),
            userId: user.id,
            title: title,
            courseCode: _course,
            type: _type,
            assignDate: DateTime.now().toUtc(),
            dueDate: due,
            semesterCode: semester,
            isCompleted: false,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }
      ref.invalidate(allTasksStreamProvider);
      if (!mounted) return;
      showAppSnackBar(context, _task == null ? 'Task added' : 'Task saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _problem = AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final mine = ref.watch(userEnrollmentsProvider).value ?? const <String>[];
    final codes = {...mine, if (_course != null) _course!}.toList();
    const side = EdgeInsets.symmetric(horizontal: EwuSpace.lg);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, EwuSpace.xs, 0, EwuSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: side, child: Text(_task == null ? 'Add a task' : 'Change the task', style: EwuText.title(c.textPrimary))),
          const SizedBox(height: EwuSpace.md),
          if (codes.isNotEmpty) ...[
            EwuCoursePicker(
              padding: side,
              codes: [...codes, _none],
              selected: _course ?? _none,
              onSelected: (v) => setState(() => _course = v == _none ? null : v),
            ),
            const SizedBox(height: EwuSpace.sm),
          ],
          EwuChips<String?>(
            items: {..._types, if (_type != null && !_types.containsKey(_type)) _type!: _type!},
            selected: _type,
            onSelected: (v) => setState(() {
              _type = v;
              _problem = null;
            }),
          ),
          const SizedBox(height: EwuSpace.md),
          Padding(
            padding: side,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EwuField(
                  label: 'Title',
                  controller: _title,
                  hint: 'For example Chapter 3',
                  capitalization: TextCapitalization.sentences,
                  action: TextInputAction.done,
                ),
                EwuFieldPair(
                  EwuTapField(
                    label: 'Date',
                    value: _day == null ? null : DateFormat('EEE, d MMM').format(_day!),
                    hint: 'Choose',
                    onTap: _pickDay,
                  ),
                  EwuTapField(label: 'Time', value: _time.format(context), hint: '', onTap: _pickTime),
                ),
                if (_problem != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: EwuSpace.sm),
                    child: Semantics(liveRegion: true, child: Text(_problem!, style: EwuText.label(c.error, weight: FontWeight.w500))),
                  ),
                EwuPillButton(
                  label: _task == null ? 'Save task' : 'Save changes',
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
