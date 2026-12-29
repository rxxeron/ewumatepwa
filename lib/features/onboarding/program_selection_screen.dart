import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/ewu_theme_extension.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/utils/course_utils.dart';
import '../../core/utils/error_utils.dart';
import '../../core/utils/normalize.dart';
import '../../core/widgets/ewu_campus.dart';
import '../../core/widgets/primitives/ewu_empty_state.dart';
import '../../core/widgets/primitives/ewu_form.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';
import 'data/onboarding_repository.dart';

class ProgramSelectionScreen extends ConsumerStatefulWidget {
  /// True as a step of the onboarding stepper, which owns the background.
  final bool embedded;

  /// Called with the admitted semester once the program is saved.
  final void Function(String admittedSemester) onDone;
  const ProgramSelectionScreen({super.key, required this.onDone, this.embedded = false});

  @override
  ConsumerState<ProgramSelectionScreen> createState() => _ProgramSelectionScreenState();
}

class _ProgramSelectionScreenState extends ConsumerState<ProgramSelectionScreen> {
  List<Map<String, dynamic>> _departments = [];
  List<String> _semesters = [];
  String? _department;
  String? _program;
  String? _semester;
  bool _loading = true;
  bool _saving = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final repo = ref.read(onboardingRepositoryProvider);
      final (departments, semesters, profile, config) = await (
        repo.fetchDepartments(),
        repo.fetchSemesters(),
        repo.fetchUserProfile(),
        repo.getActiveSemesterConfig(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _departments = departments;
        // The semester list may not have the running one or the saved one yet.
        String? add(Object? code) {
          final wanted = normSemester('${code ?? ''}');
          if (semesterOrder(wanted) == null) return null;
          final known = semesters.where((s) => normSemester(s) == wanted).firstOrNull;
          if (known == null) semesters.insert(0, wanted);
          return known ?? wanted;
        }

        add(config['current_semester_code']);
        _semester = add(profile['admitted_semester']);
        _semesters = semesters;
        _department = departments.any((d) => d['name'] == profile['department_name']) ? '${profile['department_name']}' : null;
        _program = _programs.containsKey(profile['program_code']) ? '${profile['program_code']}' : null;
      });
    } catch (e) {
      if (mounted) setState(() => _problem = AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic>? get _dept => _departments.where((d) => d['name'] == _department).firstOrNull;
  bool get _twoSemesters => CourseUtils.isBiTrack('${_dept?['track'] ?? ''}');

  /// Programme code to its name, of the chosen department.
  Map<String, String> get _programs =>
      {for (final p in _dept?['programs'] as List? ?? const []) '${p['id']}': '${p['title']}'};

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(onboardingRepositoryProvider).saveProgram(
          _program!, _programs[_program] ?? _program!, _department!, _semester!, '${_dept?['track'] ?? 'tri_semester'}');
      if (mounted) widget.onDone(_semester!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AuthErrorUtils.getFriendlyMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    if (_loading) return const EwuLoading();
    if (_problem != null || _departments.isEmpty) {
      return EwuEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load the departments',
        subtitle: _problem ?? 'Check your internet and try again.',
        actionLabel: 'Try again',
        onAction: _load,
      );
    }
    final semesters = [
      for (final s in _semesters)
        if (!_twoSemesters || s == _semester || !normSemester(s).contains('summer')) s,
    ];
    return EwuFormPage(
      embedded: widget.embedded,
      bottom: [
        EwuPillButton(
          label: 'Continue',
          height: 52,
          isLoading: _saving,
          onPressed: _saving || _department == null || _program == null || _semester == null ? null : _save,
        ),
      ],
      children: [
        Text('What are you studying?', style: EwuText.display(c.textPrimary)),
        const SizedBox(height: EwuSpace.xs),
        Text('This decides your semesters, credits and grading scale.', style: EwuText.body(c.textSecondary)),
        const SizedBox(height: EwuSpace.lg),
        EwuSelect<String>(
          label: 'Department',
          icon: Icons.account_balance_outlined,
          hint: 'Choose',
          value: _department,
          items: {for (final d in _departments) '${d['name']}': '${d['name']}'},
          onChanged: (v) => setState(() {
            _department = v;
            _program = _programs.length == 1 ? _programs.keys.first : null;
            if (_twoSemesters && normSemester(_semester ?? '').contains('summer')) _semester = null;
          }),
        ),
        EwuSelect<String>(
          label: 'Programme',
          icon: Icons.school_outlined,
          hint: _department == null ? 'Choose the department first' : 'Choose',
          value: _program,
          items: _programs,
          onChanged: _department == null ? null : (v) => setState(() => _program = v),
        ),
        EwuSelect<String>(
          label: 'First semester',
          icon: Icons.event_outlined,
          hint: 'Choose',
          value: _semester,
          items: {for (final s in semesters) s: semesterLabel(s)},
          onChanged: (v) => setState(() => _semester = v),
        ),
        if (_department != null)
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: c.textSecondary),
              const SizedBox(width: EwuSpace.xs),
              Expanded(
                child: Text(_twoSemesters ? 'Two semesters a year.' : 'Three semesters a year.',
                    style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
              ),
            ],
          ),
      ],
    );
  }
}
