import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/ewu_theme_extension.dart';
import '../../core/theme/ewu_tokens.dart';
import '../../core/utils/course_utils.dart';
import '../../core/utils/error_utils.dart';
import '../../core/utils/grade_helper.dart';
import '../../core/utils/normalize.dart';
import '../../core/utils/refresh_utils.dart';
import '../../core/widgets/ewu_campus.dart';
import '../../core/widgets/ewumate_app_bar.dart';
import '../../core/widgets/glass_kit.dart';
import '../../core/widgets/primitives/ewu_course_code.dart';
import '../../core/widgets/primitives/ewu_empty_state.dart';
import '../../core/widgets/primitives/ewu_form.dart';
import '../../core/widgets/primitives/ewu_group.dart';
import '../../core/widgets/primitives/ewu_picker.dart';
import '../../core/widgets/primitives/ewu_pill_button.dart';
import '../../core/widgets/primitives/ewu_search_field.dart';
import '../../core/widgets/primitives/ewu_stats.dart';
import '../advising/advising_routes.dart';
import '../advising/presentation/widgets/section_tile.dart';
import '../advising/presentation/widgets/sniper/sniper_combinations.dart' show friendlyTiming;
import '../semester_progress/semester_summary_providers.dart' show gradeScaleListProvider;
import 'data/onboarding_repository.dart';
import 'presentation/profile_setup_screen.dart' show PortalImportButton;

class CourseHistoryScreen extends ConsumerStatefulWidget {
  final bool isEditMode;
  final String? admittedSemester;
  /// True as a step of the onboarding stepper, which owns the background.
  final bool embedded;

  /// Called once onboarding's course history is saved (not in edit mode).
  final VoidCallback? onDone;
  const CourseHistoryScreen({
    super.key,
    this.isEditMode = false,
    this.admittedSemester,
    this.embedded = false,
    this.onDone,
  });

  @override
  ConsumerState<CourseHistoryScreen> createState() =>
      _CourseHistoryScreenState();
}

class _CourseHistoryScreenState extends ConsumerState<CourseHistoryScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _searching = false;
  String? _problem;

  /// Semester to its courses and grades. A course of the running semester is
  /// "CSE103_Sec2" and has no grade yet ("Ongoing").
  final Map<String, Map<String, String>> _history = {};

  /// [_history] as it was loaded. Null until then: nothing is ever saved from a
  /// page that could not load, as that would empty the student's record.
  String? _before;

  final Map<String, List<String>> _selectedSectionIds = {};
  final Map<String, Map<String, dynamic>> _selectedCoursesMetadata = {};
  Map<String, String> _names = {};
  Map<String, double> _credits = {};

  List<String> _allSemesters = [];
  String _runningSemester = '';
  String? _admittedSemester;
  String? _semester;

  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _catalog = [];
  String? _open;

  String get _key => normSemester(_semester ?? '');
  bool get _isRunning => _key == normSemester(_runningSemester);
  bool get _changed => _before != null && jsonEncode(_history) != _before;
  Map<String, String> get _chosen => _history[_key] ?? const {};

  static String _codeOf(String key) => key.split('_Sec').first;
  static bool _failed(String grade) => const {'F', 'F*', 'W', 'I', 'R', 'U', 'ONGOING'}.contains(grade.toUpperCase());

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final repo = ref.read(onboardingRepositoryProvider);
      final config = await repo.getActiveSemesterConfig();
      final semesterType = config['track']?.toString() ?? 'tri_semester';
      final (allSems, profileData, completed, enrolled, catalog) = await (
        repo.getAllSemesters(semesterType: semesterType),
        repo.fetchUserProfile(),
        repo.fetchCompletedCourses(),
        repo.fetchActiveEnrollments(),
        repo.fetchCourseCatalog(),
      ).wait;
      if (!mounted) return;
      _names = {for (final c in catalog) '${c['code']}': '${c['name'] ?? ''}'};
      _credits = {
        for (final c in catalog)
          if (c['credit_val'] is num) '${c['code']}': (c['credit_val'] as num).toDouble(),
      };
      _runningSemester =
          '${config['current_semester_code'] ?? semesterLabel(termOn(DateTime.now())).replaceAll(' ', '')}';
      _allSemesters = allSems;
      _history.clear();
      _selectedSectionIds.clear();
      _selectedCoursesMetadata.clear();
      for (final row in completed) {
        (_history[normSemester('${row['semester_code']}')] ??= {})['${row['course_code']}'] = '${row['grade'] ?? 'Ongoing'}';
      }
      final running = normSemester(_runningSemester);
      for (final row in enrolled) {
        // Only the running semester. A planned course, or one still waiting for
        // its grade, is not a finished course and must not be saved as one.
        if (normSemester('${row['semester_code'] ?? _runningSemester}') != running) continue;
        final code = '${row['course_code']}', section = '${row['section'] ?? ''}', id = '${row['section_id'] ?? ''}';
        final key = section.isEmpty ? code : '${code}_Sec$section';
        (_history[running] ??= {})[key] = 'Ongoing';
        if (id.isNotEmpty) _selectedSectionIds[key] = [id];
        _selectedCoursesMetadata[key] = {'id': id, 'code': code, 'section': section, 'name': _names[code] ?? code};
      }
      _admittedSemester = (widget.admittedSemester ?? '').isNotEmpty
          ? widget.admittedSemester
          : '${profileData['admitted_semester'] ?? ''}';
      _pickSemesters(profileData, semesterType);

      final first = _allSemesters.indexWhere((s) => normSemester(s) == normSemester(_admittedSemester ?? ''));
      _semester = _allSemesters.isEmpty ? _runningSemester : _allSemesters[first == -1 ? 0 : first];
      _before = jsonEncode(_history);
      await _loadCatalog();
    } catch (e) {
      if (mounted) setState(() => _problem = AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The semesters from the first one to the running one, by the rules of the
  /// programme (pharmacy starts in summer; two-semester programmes have none).
  void _pickSemesters(Map<String, dynamic> profileData, String semesterType) {
    final programName =
        (profileData['department_name'] ??
                profileData['program_code'] ??
                "")
            .toString()
            .toLowerCase();

    final actualAdmission = _admittedSemester ?? '';
    final isFallAdmitted = actualAdmission.toLowerCase().contains('fall');

    if (!widget.isEditMode &&
        programName.contains("pharmacy") &&
        _admittedSemester != null &&
        _admittedSemester!.toLowerCase().startsWith("fall")) {
      final year = _admittedSemester!.replaceAll(RegExp(r'[^0-9]'), '');
      final forcedSummer = "Summer$year";

      if (!_allSemesters.contains(forcedSummer)) {
        final fallIdx = _allSemesters.indexOf(_admittedSemester!);
        if (fallIdx != -1) {
          _allSemesters.insert(fallIdx, forcedSummer);
        } else {
          _allSemesters.add(forcedSummer);
        }
      }
      _admittedSemester = forcedSummer;
    }

    final isForcedSummer = programName.contains("pharmacy") && (_admittedSemester?.toLowerCase().contains('summer') ?? false);

    if (!isForcedSummer && CourseUtils.isBiTrack(semesterType) && (_admittedSemester?.toLowerCase().contains('summer') ?? false)) {
      final yearMatch = RegExp(r'\d{4}').firstMatch(_admittedSemester!);
      final year = yearMatch?.group(0) ?? '2026';
      _admittedSemester = 'Spring$year';
    }

    if (_admittedSemester != null && !_allSemesters.contains(_admittedSemester)) {
      _allSemesters.add(_admittedSemester!);
    }
    if (!_allSemesters.contains(_runningSemester)) {
      _allSemesters.add(_runningSemester);
    }

    _allSemesters.sort((a, b) {
      final reg = RegExp(r'^([a-zA-Z]+)(\d{4})$');
      final matchA = reg.firstMatch(a);
      final matchB = reg.firstMatch(b);
      if (matchA != null && matchB != null) {
        final yearA = int.parse(matchA.group(2)!);
        final yearB = int.parse(matchB.group(2)!);
        if (yearA != yearB) return yearA.compareTo(yearB);
        int getSeasonWeight(String s) {
          final season = s.toLowerCase();
          if (season.contains('spring')) return 1;
          if (season.contains('summer')) return 2;
          if (season.contains('fall')) return 3;
          return 4;
        }
        return getSeasonWeight(matchA.group(1)!).compareTo(getSeasonWeight(matchB.group(1)!));
      }
      return a.compareTo(b);
    });

    String clean(String s) => normSemester(s);

    final admIdx = _allSemesters.indexWhere((s) => clean(s) == clean(_admittedSemester ?? ''));
    final runIdx = _allSemesters.indexWhere((s) => clean(s) == clean(_runningSemester));

    if (runIdx != -1) {
      _runningSemester = _allSemesters[runIdx];
    }

    if (admIdx != -1 && runIdx != -1) {
      final startIndex = admIdx;
      final endIndex = (runIdx > admIdx) ? runIdx : admIdx;
      _allSemesters = _allSemesters.sublist(startIndex, endIndex + 1);
    } else if (runIdx != -1) {
      _allSemesters = _allSemesters.sublist(0, runIdx + 1);
    }

    if (CourseUtils.isBiTrack(semesterType)) {
      if (!isFallAdmitted) {
        _allSemesters = _allSemesters.where((s) => !s.toLowerCase().contains('summer')).toList();
      } else {
        bool summerFound = false;
        _allSemesters = _allSemesters.where((s) {
          if (s.toLowerCase().contains('summer')) {
            if (summerFound) return false;
            summerFound = true;
            return true;
          }
          return true;
        }).toList();
      }
    }
  }

  Future<void> _loadCatalog() async {
    final semester = _semester;
    if (semester == null) return;
    setState(() => _searching = true);
    try {
      final catalog = await ref
          .read(onboardingRepositoryProvider)
          .fetchCourseCatalog(semester: semester, isCurrent: _isRunning, searchQuery: _search.text);
      if (mounted && semester == _semester) setState(() => _catalog = catalog);
    } catch (e) {
      if (mounted) _say(AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _loadCatalog);
  }

  void _goTo(String semester) {
    _debounce?.cancel();
    _search.clear();
    setState(() {
      _semester = semester;
      _catalog = [];
      _open = null;
    });
    _loadCatalog();
  }

  // --------------------------------------------------------------------- save

  Future<void> _save() async {
    if (_before == null || _saving) return;
    setState(() => _saving = true);
    final running = _history[normSemester(_runningSemester)] ?? const <String, String>{};
    try {
      final repo = ref.read(onboardingRepositoryProvider);
      await repo.saveCourseHistory(
        _history,
        [for (final key in running.keys) ...?_selectedSectionIds[key]],
        _runningSemester,
        enrolledCourseDetails: [
          for (final key in running.keys)
            {
              'id': _selectedCoursesMetadata[key]?['id'],
              'code': _codeOf(key),
              'name': '${_selectedCoursesMetadata[key]?['name'] ?? _codeOf(key)}',
              'section': '${_selectedCoursesMetadata[key]?['section'] ?? (key.contains('_Sec') ? key.split('_Sec').last : '')}',
            },
        ],
      );
      if (!widget.isEditMode) await repo.completeOnboarding();
      if (!mounted) return;
      _before = jsonEncode(_history);
      if (widget.isEditMode) {
        RefreshUtils.refreshAcademicData(ref);
        _say('Courses saved');
        Navigator.pop(context);
      } else if (widget.onDone != null) {
        widget.onDone!();
      } else {
        context.go('/dashboard');
      }
    } catch (e) {
      if (mounted) _say(AuthErrorUtils.getFriendlyMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _next() {
    final at = _allSemesters.indexOf(_semester ?? '');
    if (_isRunning || at == -1 || at + 1 >= _allSemesters.length) {
      _save();
    } else {
      _goTo(_allSemesters[at + 1]);
    }
  }

  Future<void> _askBeforeLeaving() async {
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save your changes?'),
        content: const Text('They change your CGPA and your degree progress.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Leave without saving')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (save == null || !mounted) return;
    save ? await _save() : Navigator.pop(context);
  }

  // ------------------------------------------------------------------ courses

  int _parseTimeToMinutes(String timeStr) {
    if (timeStr.isEmpty) return 0;
    try {
      final parts = timeStr.split(' ');
      final hm = parts[0].split(':');
      int h = int.parse(hm[0]);
      int m = int.parse(hm[1]);
      if (parts.length > 1) {
        if (parts[1].toUpperCase() == 'PM' && h < 12) h += 12;
        if (parts[1].toUpperCase() == 'AM' && h == 12) h = 0;
      }
      return h * 60 + m;
    } catch (_) {
      return 0;
    }
  }

  bool _hasTimeConflict(List<dynamic> sched1, List<dynamic> sched2) {
    for (final s1 in sched1) {
      if (s1 is! Map) continue;
      final day1 = s1['day']?.toString() ?? '';
      final start1 = _parseTimeToMinutes(
        s1['startTime']?.toString() ?? s1['start_time']?.toString() ?? '',
      );
      final end1 = _parseTimeToMinutes(
        s1['endTime']?.toString() ?? s1['end_time']?.toString() ?? '',
      );
      if (day1.isEmpty || start1 == 0 || end1 == 0) continue;

      for (final s2 in sched2) {
        if (s2 is! Map) continue;
        final day2 = s2['day']?.toString() ?? '';
        final start2 = _parseTimeToMinutes(
          s2['startTime']?.toString() ?? s2['start_time']?.toString() ?? '',
        );
        final end2 = _parseTimeToMinutes(
          s2['endTime']?.toString() ?? s2['end_time']?.toString() ?? '',
        );
        if (day2.isEmpty || start2 == 0 || end2 == 0) continue;

        bool dayOverlap = false;
        for (int i = 0; i < day1.length; i++) {
          if (day2.contains(day1[i]) && day1[i].trim().isNotEmpty) {
            dayOverlap = true;
            break;
          }
        }

        if (dayOverlap && start1 < end2 && start2 < end1) {
          return true;
        }
      }
    }
    return false;
  }

  /// The grade [code] was passed with in another semester, or null.
  String? _passedGrade(String code) {
    for (final e in _history.entries) {
      if (e.key == _key) continue;
      for (final c in e.value.entries) {
        if (_codeOf(c.key) == code && !_failed(c.value)) return c.value;
      }
    }
    return null;
  }

  Future<String?> _pickGrade(String code, [String? now]) {
    final policy = GradeHelper.getPolicyForSemester(_semester ?? '');
    final served = [
      for (final s in ref.read(gradeScaleListProvider).value ?? const [])
        if (s.policy == policy) s.grade as String,
    ];
    return showEwuPicker<String>(
      context,
      title: 'Grade in $code',
      selected: now,
      options: [for (final g in {...GradeHelper.gradesFor(policy), 'W', 'I', 'R', ...served}) EwuOption(g, g)],
    );
  }

  Future<void> _toggle(Map<String, dynamic> course) async {
    final code = '${course['code']}', section = '${course['section'] ?? ''}';
    final key = _isRunning && section.isNotEmpty ? '${code}_Sec$section' : code;
    if (_chosen.containsKey(key)) return _remove(key);

    var grade = 'Ongoing';
    if (_isRunning) {
      final schedule = course['schedule'] as List? ?? const [];
      for (final other in _chosen.keys) {
        if (_codeOf(other) == code) continue;
        final meta = _selectedCoursesMetadata[other];
        final theirs = meta?['schedule'] as List? ??
            _catalog.where((c) => '${c['code']}_Sec${c['section']}' == other).firstOrNull?['schedule'] as List? ??
            const [];
        if (_hasTimeConflict(schedule, theirs)) {
          return _say('$code is at the same time as ${_codeOf(other)}.');
        }
      }
    } else {
      final picked = await _pickGrade(code);
      if (picked == null || !mounted) return;
      grade = picked;
    }
    setState(() {
      final here = _history[_key] ??= {};
      // One section of a course at a time.
      for (final k in here.keys.where((k) => _codeOf(k) == code).toList()) {
        here.remove(k);
        _selectedSectionIds.remove(k);
        _selectedCoursesMetadata.remove(k);
      }
      here[key] = grade;
      if (course['id'] != null) _selectedSectionIds[key] = ['${course['id']}'];
      _selectedCoursesMetadata[key] = {...course};
    });
  }

  void _remove(String key) => setState(() {
        _history[_key]?.remove(key);
        if (_history[_key]?.isEmpty ?? false) _history.remove(_key);
        _selectedSectionIds.remove(key);
        _selectedCoursesMetadata.remove(key);
      });

  Future<void> _changeGrade(String key) async {
    final grade = await _pickGrade(_codeOf(key), _chosen[key]);
    if (grade != null && mounted) setState(() => _history[_key]![key] = grade);
  }

  String _creditText(String code) {
    final v = _credits[code];
    if (v == null) return '';
    return '${v == v.roundToDouble() ? v.round() : v} ${v == 1 ? 'credit' : 'credits'}';
  }

  // --------------------------------------------------------------------- page

  @override
  Widget build(BuildContext context) {
    final edit = widget.isEditMode;
    final Widget body;
    if (_loading) {
      body = const EwuLoading();
    } else if (_problem != null) {
      body = EwuEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load your courses',
        subtitle: _problem!,
        actionLabel: 'Try again',
        onAction: _load,
      );
    } else {
      body = _page(context);
    }
    if (!edit) return FullGradientScaffold(embedded: widget.embedded, body: body);
    return EwuBack(
      onBack: _saving ? () => _say('Still saving.') : (_changed ? _askBeforeLeaving : null),
      child: FullGradientScaffold(appBar: const EWUmateAppBar(title: 'Edit courses', showBack: true), body: body),
    );
  }

  Widget _page(BuildContext context) {
    final c = context.ewuColors;
    final edit = widget.isEditMode;
    final chosen = _chosen.entries.toList();
    final name = semesterLabel(_semester ?? '');
    final last = _isRunning || _semester == _allSemesters.lastOrNull;
    final first = _semester == _allSemesters.firstOrNull;
    final typed = _search.text.trim().isNotEmpty;

    // The running semester lists sections, so a course is one row that opens.
    final codes = <String>{for (final e in _catalog) '${e['code']}'}.toList();

    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, 0),
                  sliver: SliverList.list(
                    children: [
                      if (edit)
                        EwuSelect<String>(
                          label: 'Semester',
                          icon: Icons.event_outlined,
                          value: _semester,
                          items: {for (final s in _allSemesters) s: semesterLabel(s)},
                          onChanged: _goTo,
                        )
                      else ...[
                        Text(_isRunning ? 'What are you taking now?' : 'Add the courses you finished',
                            style: EwuText.display(c.textPrimary)),
                        const SizedBox(height: EwuSpace.xs),
                        Text(
                          _isRunning
                              ? 'Pick your sections of $name.'
                              : 'Import them from the EWU portal, or add them yourself, one semester at a time.',
                          style: EwuText.body(c.textSecondary),
                        ),
                        const SizedBox(height: EwuSpace.md),
                      ],
                      PortalImportButton(
                        onTap: () async {
                          await context.push(AdvisingHub.tab(AdvisingHubTab.portal));
                          if (mounted) _load();
                        },
                      ),
                      const SizedBox(height: EwuSpace.sm),
                      EwuSearchField(controller: _search, hint: 'Search by course code', onChanged: _onSearch),
                      EwuHeading(name, side: '${chosen.length} ${chosen.length == 1 ? 'course' : 'courses'}', sideColor: c.accent),
                      if (chosen.isEmpty)
                        Text(_isRunning ? 'No sections picked yet.' : 'Nothing added for this semester yet.',
                            style: EwuText.body(c.textSecondary))
                      else
                        EwuGroup(children: [for (final e in chosen) _chosenRow(context, e.key, e.value)]),
                      EwuHeading(typed ? 'Found' : 'All courses'),
                      if (codes.isEmpty)
                        Text(_searching ? 'Searching' : 'No course found. Try fewer letters.', style: EwuText.body(c.textSecondary)),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.md),
                  sliver: SliverList.builder(itemCount: codes.length, itemBuilder: (_, i) => _catalogRow(context, codes[i])),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xs),
            child: SizedBox(
              width: double.infinity,
              child: EwuPillButton(
                label: edit ? 'Save changes' : (last ? 'Save and continue' : 'Next semester'),
                height: 52,
                isLoading: _saving,
                onPressed: _saving || (edit && !_changed) ? null : (edit ? _save : _next),
              ),
            ),
          ),
          if (!edit && first && !last && chosen.isEmpty)
            TextButton(onPressed: () => _goTo(_allSemesters.last), child: const Text('I have no past courses')),
          const SizedBox(height: EwuSpace.xs),
        ],
      ),
    );
  }

  Widget _chosenRow(BuildContext context, String key, String grade) {
    final c = context.ewuColors;
    final code = _codeOf(key), name = _names[code] ?? '';
    final section = key.contains('_Sec') ? key.split('_Sec').last : '';
    final ongoing = grade.toUpperCase() == 'ONGOING';
    return InkWell(
      onTap: _isRunning ? null : () => _changeGrade(key),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            EwuCourseCode(code),
            const SizedBox(width: EwuSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name.isEmpty ? code : name,
                      style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                  Text([if (section.isNotEmpty) 'Section $section', _creditText(code)].where((s) => s.isNotEmpty).join(', '),
                      style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                ],
              ),
            ),
            if (!_isRunning)
              Text(ongoing ? 'Add grade' : grade,
                  style: ongoing ? EwuText.label(c.accent) : EwuText.body(c.textPrimary, weight: FontWeight.w600)),
            IconButton(
              tooltip: 'Remove $code',
              icon: Icon(Icons.close_rounded, size: 20, color: c.textSecondary),
              onPressed: () => _remove(key),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catalogRow(BuildContext context, String code) {
    final c = context.ewuColors;
    final rows = [for (final e in _catalog) if ('${e['code']}' == code) e];
    final passed = _passedGrade(code);
    final here = _chosen.keys.where((k) => _codeOf(k) == code).firstOrNull;
    final sections = _isRunning && rows.first['section'] != null;
    final open = _open == code && passed == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.xs),
      child: EwuGroup(
        children: [
          EwuRow(
            title: '${rows.first['name'] ?? code}',
            subtitle: [code, if (passed != null) 'passed with $passed' else _creditText(code)].where((s) => s.isNotEmpty).join(', '),
            onTap: passed != null
                ? null
                : sections
                    ? () => setState(() => _open = open ? null : code)
                    : () => _toggle(rows.first),
            trailing: passed != null
                ? Icon(Icons.done_all_rounded, color: c.success, semanticLabel: 'Passed')
                : sections
                    ? Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.textSecondary)
                    : Icon(here != null ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                        color: c.accent, semanticLabel: here != null ? 'Added' : 'Add'),
          ),
          if (open)
            Column(
              children: [
                for (final r in rows)
                  SectionTile(
                    section: '${r['section']}',
                    faculty: '${r['faculty'] ?? 'TBA'}',
                    times: [
                      friendlyTiming([
                        for (final s in (r['schedule'] as List? ?? const []).whereType<Map>())
                          '${s['day'] ?? ''} ${s['startTime'] ?? s['start_time'] ?? ''}-${s['endTime'] ?? s['end_time'] ?? ''}',
                      ].join(', ')),
                    ],
                    selected: here == '${code}_Sec${r['section']}',
                    onTap: () => _toggle(r),
                    trailing: Icon(
                      here == '${code}_Sec${r['section']}' ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                      color: c.accent,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
