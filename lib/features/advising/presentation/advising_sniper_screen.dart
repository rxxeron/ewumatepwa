import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers/feature_flag_provider.dart';
import '../../../core/repositories/auth_repository.dart';
import '../../../core/services/advising_sniper_service.dart';
import '../../../core/services/telemetry_service.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_tabs.dart';
import '../../../core/widgets/screen_lock_gate.dart';
import '../../../core/widgets/screenshot_guard.dart';
import '../../auth/auth_providers.dart';
import '../advising_run.dart';
import 'widgets/sniper/advising_choices_page.dart';
import 'widgets/sniper/advising_run_view.dart';
import 'widgets/sniper/sniper_automation_tab.dart';
import 'widgets/sniper/sniper_combinations.dart';
import 'widgets/sniper/sniper_faculty_tab.dart';
import '../../../core/services/saved_password_cleanup.dart';

/// Plans next semester's sections and registers them on the portal, at the
/// student's advising time or at once.
class AdvisingSniperScreen extends ConsumerStatefulWidget {
  const AdvisingSniperScreen({super.key});

  @override
  ConsumerState<AdvisingSniperScreen> createState() => _AdvisingSniperScreenState();
}

class _AdvisingSniperScreenState extends ConsumerState<AdvisingSniperScreen> with SingleTickerProviderStateMixin {
  static const _prefsKey = advisingPlanKey;

  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));
  final _id = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;

  /// Shows the plan; the connect form otherwise.
  bool _connected = false;
  bool _connecting = false;
  bool _busy = false;
  String? _problem;

  double _credits = 0;
  List<Map<String, dynamic>> _catalog = [];

  /// Course code to the sections wanted, best first; the courses are in the
  /// order to register them.
  Map<String, List<Map<String, dynamic>>> _picks = {};
  bool _savedOnServer = false;

  /// The advising time in Bangladesh; null until the student sets it.
  DateTime? _start;
  final _left = ValueNotifier<Duration?>(null);
  Timer? _clock;

  // The run on the server.
  String? _jobId;
  String _state = 'IDLE';
  Map<String, dynamic> _enrolled = {};
  Map<String, dynamic> _results = {};
  List<String> _log = [];
  bool _showRun = false;
  bool _stopping = false;
  String? _runProblem;
  Timer? _poll;
  bool _asking = false;

  String get _uid => ref.read(currentUserProvider)?.id ?? '';
  AdvisingSniperService get _service => ref.read(advisingSniperServiceProvider);
  bool get _startIsAhead => _start != null && _start!.isAfter(bdtNow());

  /// The server holds the plan and waits. A plan whose time is long past was
  /// never run and never will be, so it does not count.
  bool get _armed =>
      armedStates.contains(_state) && _start != null && bdtNow().difference(_start!) < const Duration(minutes: 5);

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    // The ID from the profile, which may still be loading.
    ref.listenManual(profileProvider, fireImmediately: true, (_, profile) {
      if (_id.text.isEmpty) _id.text = profile.value?.studentId ?? '';
    });
    _load();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _poll?.cancel();
    _tabs.dispose();
    _left.dispose();
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  void _tick() {
    final left = _start?.difference(bdtNow());
    final before = _left.value;
    _left.value = left == null || left.isNegative ? null : left;
    // The server signs in shortly before the time: from then on, watch it.
    if (armedStates.contains(_state) && _jobId != null && _poll == null && left != null && left.inSeconds < 30 && left.inMinutes > -5) {
      _watch();
    }
    if (before != null && _left.value == null && mounted) setState(() {});
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _formatBdtIso(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$y-$m-${d}T$h:$min:$s+06:00';
  }

  DateTime _parseToBdt(String raw) {
    final parsed = DateTime.parse(raw);
    final bdt = parsed.toUtc().add(const Duration(hours: 6));
    return DateTime(bdt.year, bdt.month, bdt.day, bdt.hour, bdt.minute, bdt.second);
  }

  static Map<String, List<Map<String, dynamic>>> _readPicks(Object? raw) => raw is! Map
      ? {}
      : {
          for (final e in raw.entries)
            '${e.key}': [for (final s in e.value as List) Map<String, dynamic>.from(s as Map)],
        };

  DateTime? _readStart(Object? raw) {
    if (raw == null) return null;
    try {
      final t = _parseToBdt('$raw');
      return t.isAfter(bdtNow()) ? t : null;
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------- load and keep

  Future<void> _load() async {
    await _loadFromPhone();
    await _loadFromServer();
  }

  Future<void> _loadFromPhone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      final data = raw == null || raw.isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>;
      if (data != null && data.containsKey('password')) {
        // Up to 1.3.0 the portal password was kept here as plain text.
        data.remove('password');
        await prefs.setString(_prefsKey, jsonEncode(data));
      }
      final password = _uid.isEmpty ? null : await AdvisingPasswordStore.read(_uid);
      if (!mounted) return;
      // A plan another student left on this phone stays theirs.
      if (data == null || (data['owner'] != null && data['owner'] != _uid)) {
        return;
      }
      setState(() {
        if ('${data['student_id'] ?? ''}'.isNotEmpty) _id.text = '${data['student_id']}';
        _password.text = password ?? '';
        final profile = data['portal_profile'];
        _credits = ((profile is Map ? profile['CreditsCompleted'] : null) as num? ?? data['credits_completed'] as num? ?? 0).toDouble();
        _catalog = [for (final c in data['catalog_courses'] as List? ?? const []) Map<String, dynamic>.from(c as Map)];
        _picks = _readPicks(data['course_preferences']);
        _start = _readStart(data['scheduled_time']);
        _jobId = data['active_job_id']?.toString();
        _connected = _catalog.isNotEmpty;
      });
      _tick();
    } catch (e) {
      debugPrint('[Advising] Saved plan not read: $e');
    }
  }

  Future<void> _loadFromServer() async {
    try {
      final id = _id.text.trim();
      final res = await _service.loadSniperConfig(studentId: id.isEmpty ? null : id);
      if (res['found'] != true || res['job'] is! Map || !mounted) return;
      final job = Map<String, dynamic>.from(res['job'] as Map);
      final state = '${job['state'] ?? 'IDLE'}';
      final touched = DateTime.tryParse('${job['updated_at'] ?? ''}');
      // A run that has not written anything for ten minutes is dead, not running.
      final alive = touched == null || DateTime.now().difference(touched).inMinutes < 10;
      setState(() {
        if ('${job['student_id'] ?? ''}'.isNotEmpty) _id.text = '${job['student_id']}';
        if (_password.text.isEmpty) _password.text = '${job['portal_password'] ?? ''}';
        _credits = (job['credits_completed'] as num?)?.toDouble() ?? _credits;
        _start = _readStart(job['scheduled_time']) ?? _start;
        if (_picks.isEmpty) {
          _picks = _inOrder(_readPicks(job['course_preferences']), job['combinations']);
          _savedOnServer = _picks.isNotEmpty;
        }
        _jobId = job['id']?.toString();
        _state = state == 'BURST_ACTIVE' && !alive ? 'DISARMED' : state;
        if (job['enrolled'] is Map) _enrolled = Map<String, dynamic>.from(job['enrolled'] as Map);
        if (job['logs'] is List) _log = [for (final l in job['logs'] as List) '$l'];
        _showRun = _state == 'BURST_ACTIVE';
        if (_showRun) _connected = true;
      });
      _tick();
      if (_showRun) _watch();
    } catch (e) {
      debugPrint('[Advising] Plan on the server not read: $e');
    }
  }

  /// A saved map loses its order; the first saved combination still has it.
  static Map<String, List<Map<String, dynamic>>> _inOrder(
      Map<String, List<Map<String, dynamic>>> picks, Object? combinations) {
    final first = combinations is List && combinations.isNotEmpty ? combinations.first : null;
    final courses = first is Map && first['courses'] is List ? first['courses'] as List : const [];
    final codes = <String>{for (final c in courses) '${(c as Map)['course_code'] ?? ''}'.trim().toUpperCase(), ...picks.keys};
    return {for (final code in codes) if (picks[code] != null) code: picks[code]!};
  }

  /// Keeps the plan on this phone. The password is not part of it.
  Future<void> _keep() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'owner': _uid,
          'student_id': _id.text.trim(),
          'credits_completed': _credits,
          'catalog_courses': _catalog,
          'course_preferences': _picks,
          'scheduled_time': _start == null ? null : _formatBdtIso(_start!),
          'active_job_id': _jobId,
          'saved_at': DateTime.now().toIso8601String(),
        }),
      );
    } catch (e) {
      debugPrint('[Advising] Plan not kept: $e');
    }
  }

  // -------------------------------------------------------------------- portal

  Future<void> _connect() async {
    final id = _id.text.trim(), password = _password.text.trim();
    if (id.isEmpty || password.isEmpty) {
      setState(() => _problem = 'Enter your student ID and portal password.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _connecting = true;
      _problem = null;
    });
    try {
      final res = await _service.loginAndFetchPortal(studentId: id, password: password);
      final profile = Map<String, dynamic>.from(res['profile'] as Map? ?? {});
      if (!mounted) return;
      setState(() {
        _credits = (profile['CreditsCompleted'] as num?)?.toDouble() ?? _credits;
        _catalog = [for (final c in res['courses'] as List? ?? const []) Map<String, dynamic>.from(c as Map)];
        _connected = true;
      });
      if (_uid.isNotEmpty) await AdvisingPasswordStore.write(_uid, password);
      await _keep();
      _say('${_catalog.length} open courses loaded');
    } catch (e) {
      if (!mounted) return;
      final why = _reason(e);
      setState(() => _problem = why);
      if (_connected) _say(why);
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  /// The server's own words when it gave any.
  static String _reason(Object e) {
    final text = '$e'.replaceFirst('Exception: ', '');
    return e is Exception && '$e'.startsWith('Exception: ') && text.length < 200 ? text : AuthErrorUtils.getFriendlyMessage(e);
  }

  void _toggle(String courseCode, Map<String, dynamic> sec) {
    final code = courseCode.trim().toUpperCase();
    final secNum = sec['section'].toString().trim();
    final list = List<Map<String, dynamic>>.from(_picks[code] ?? []);
    final existingIdx = list.indexWhere((s) => s['section'].toString().trim() == secNum);

    if (existingIdx != -1) {
      list.removeAt(existingIdx);
    } else {
      list.add({
        'course_code': code,
        'section': secNum,
        'section_id': sec['section_id'] ?? 0,
        'faculty': sec['faculty'] ?? sec['faculty_name'] ?? 'TBA',
        'timing': sec['timing'] ?? 'TBA',
        'room': sec['room'] ?? '',
      });
    }

    if (list.isEmpty) {
      _picks.remove(code);
    } else {
      _picks[code] = list;
    }

    // Auto-sync paired Theory <-> Lab
    final pairedCode = code.endsWith(' LAB') ? code.replaceAll(' LAB', '').trim() : '$code LAB';
    final pairedCourse = _catalog.firstWhere(
      (c) => (c['course_code'] ?? '').toString().trim().toUpperCase() == pairedCode,
      orElse: () => {},
    );
    if (pairedCourse.isNotEmpty) {
      final pairedSecs = pairedCourse['sections'] is List
          ? (pairedCourse['sections'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[];
      final synced = <Map<String, dynamic>>[];
      for (final pref in list) {
        final targetSec = pref['section'].toString().trim();
        final match = pairedSecs.firstWhere(
          (ps) => ps['section'].toString().trim() == targetSec,
          orElse: () => {},
        );
        if (match.isNotEmpty) {
          synced.add({
            'course_code': pairedCode,
            'section': targetSec,
            'section_id': match['section_id'] ?? 0,
            'faculty': match['faculty'] ?? match['faculty_name'] ?? 'TBA',
            'timing': match['timing'] ?? 'TBA',
            'room': match['room'] ?? '',
            'is_paired_auto': true,
          });
        }
      }
      if (synced.isEmpty) {
        _picks.remove(pairedCode);
      } else {
        _picks[pairedCode] = synced;
      }
    }

    setState(() => _savedOnServer = false);
    _keep();
    HapticFeedback.selectionClick();
  }

  void _reorder(List<String> newPrimaryOrder) {
    final reordered = <String, List<Map<String, dynamic>>>{};
    for (final code in newPrimaryOrder) {
      if (_picks.containsKey(code)) {
        reordered[code] = _picks[code]!;
      }
      final labCode = '$code LAB';
      if (_picks.containsKey(labCode)) {
        reordered[labCode] = _picks[labCode]!;
      }
    }
    for (final entry in _picks.entries) {
      reordered.putIfAbsent(entry.key, () => entry.value);
    }
    setState(() {
      _picks = reordered;
      _savedOnServer = false;
    });
    _keep();
    HapticFeedback.selectionClick();
  }

  // ------------------------------------------------------------ save, arm, run

  List<Map<String, dynamic>> get _choices => _picks.isEmpty ? const [] : buildRankedCombinations(_picks);

  /// False, after saying why, when the plan cannot be sent.
  bool _canSend() {
    if (_picks.isEmpty) {
      _say('Pick at least one section first.');
      return false;
    }
    if (_id.text.trim().isEmpty || _password.text.trim().isEmpty) {
      setState(() {
        _connected = false;
        _problem = 'Type your portal password again to go on.';
      });
      return false;
    }
    return true;
  }

  Future<bool> _save() async {
    if (_busy || !_canSend()) return false;
    // A plan the server waits with is replaced, not just stored.
    if (_armed) return _arm();
    setState(() => _busy = true);
    try {
      final res = await _service.saveSniperConfig(
        studentId: _id.text,
        password: _password.text,
        coursePreferences: _picks,
        combinations: _choices,
        scheduledTime: _start == null ? null : _formatBdtIso(_start!),
        creditsCompleted: _credits,
      );
      if (!mounted) return true;
      setState(() {
        _jobId = res['job_id']?.toString() ?? _jobId;
        _state = 'SAVED';
        _savedOnServer = true;
      });
      await _keep();
      TelemetryService.trackEvent('advising_sniper_saved',
          properties: {'courses_count': _picks.length, 'combos_count': _choices.length});
      HapticFeedback.mediumImpact();
      _say('Plan saved');
      return true;
    } catch (e) {
      _say(_reason(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks the server to register at the start time. Never without a time that is
  /// still ahead: the server takes a passed one to mean "now".
  Future<bool> _arm() async {
    if (_busy || !_canSend()) return false;
    if (!_startIsAhead) {
      await _pickTime(arm: true);
      return false;
    }
    setState(() => _busy = true);
    try {
      final res = await _service.armTieredSniper(
        studentId: _id.text,
        password: _password.text,
        coursePreferences: _picks,
        combinations: _choices,
        scheduledTime: _formatBdtIso(_start!),
        creditsCompleted: _credits,
      );
      if (!mounted) return true;
      setState(() {
        _jobId = '${res['job_id']}';
        _state = '${res['state'] ?? res['status'] ?? 'ARMED'}';
        _savedOnServer = true;
        _enrolled = {};
        _results = {};
        _log = [];
      });
      await _keep();
      TelemetryService.trackEvent('advising_sniper_armed',
          properties: {'courses_count': _picks.length, 'combos_count': _choices.length, 'state': _state});
      HapticFeedback.heavyImpact();
      _say('We register for you at your start time');
      return true;
    } catch (e) {
      _say(_reason(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startNow() async {
    if (_busy || !_canSend()) return;
    final codes = primaryCourseOrder(_picks);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Register now?'),
        content: Text('We sign in to the EWU portal and register you for ${codes.join(', ')}. This is real, not a test.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Register now')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _state = 'BURST_ACTIVE';
      _enrolled = {};
      _results = {};
      _log = [];
      _runProblem = null;
      _showRun = true;
    });
    try {
      final res = await _service.startManualAdvising(
        studentId: _id.text,
        password: _password.text,
        coursePreferences: _picks,
        combinations: _choices,
        scheduledTime: _start == null ? null : _formatBdtIso(_start!),
        creditsCompleted: _credits,
      );
      if (!mounted) return;
      _jobId = '${res['job_id']}';
      await _keep();
      TelemetryService.trackEvent('advising_sniper_manual_started',
          properties: {'courses_count': _picks.length, 'combos_count': _choices.length});
      _watch();
    } catch (e) {
      if (mounted) {
        setState(() {
          _state = 'FAILED';
          _runProblem = _reason(e);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks the server every three seconds until the run is over.
  void _watch() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _ask());
    _ask();
  }

  Future<void> _ask() async {
    final id = _jobId;
    if (id == null || _asking) return;
    _asking = true;
    try {
      final job = await _service.jobStatus(id);
      if (!mounted || id != _jobId) return;
      final state = '${job['state'] ?? _state}';
      setState(() {
        _state = state;
        if (job['enrolled'] is Map) _enrolled = Map<String, dynamic>.from(job['enrolled'] as Map);
        if (job['course_results'] is Map) _results = Map<String, dynamic>.from(job['course_results'] as Map);
        if (job['logs'] is List) _log = [for (final l in job['logs'] as List) '$l'];
        if (state == 'BURST_ACTIVE') _showRun = true;
      });
      if (finishedStates.contains(state)) {
        _poll?.cancel();
        _poll = null;
        if (state == 'COMPLETED') HapticFeedback.heavyImpact();
      }
    } catch (_) {
      // No connection for a moment: the next question comes in three seconds.
    } finally {
      _asking = false;
    }
  }

  Future<void> _cancel() async {
    final id = _jobId;
    if (id == null) return;
    setState(() => _stopping = true);
    try {
      await _service.cancelJob(id);
      _poll?.cancel();
      _poll = null;
      if (!mounted) return;
      setState(() => _state = 'CANCELLED');
      TelemetryService.trackEvent('advising_sniper_cancelled');
      if (!_showRun) _say('We will not register for you');
    } catch (e) {
      _say('Could not stop it. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  Future<void> _pickTime({bool arm = false}) async {
    final now = bdtNow();
    final from = _startIsAhead ? _start! : now.add(const Duration(days: 1));
    final day = await showDatePicker(
      context: context,
      initialDate: from,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
      helpText: 'Your advising date',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _startIsAhead ? TimeOfDay.fromDateTime(_start!) : const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Your advising time',
    );
    if (time == null || !mounted) return;
    final picked = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (!picked.isAfter(bdtNow())) return _say('That time has passed. Choose one that is still ahead.');
    final wasArmed = _armed;
    setState(() {
      _start = picked;
      _savedOnServer = false;
    });
    _tick();
    await _keep();
    if (arm || wasArmed) await _arm();
  }

  Future<void> _seeChoices() async {
    final use = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => AdvisingChoicesPage(_choices)));
    if (use != true || !mounted) return;
    if (await _save() && mounted) _tabs.animateTo(1);
  }

  // --------------------------------------------------------------------- pages

  @override
  Widget build(BuildContext context) {
    final locks = ref.watch(screenLocksProvider).asData?.value;
    final who = [...ref.watch(screenLockUserIdsProvider), _id.text.trim()];
    String? lock(String part) => locks?.lockedMessageFor('/advising-sniper/$part', userIdentifiers: who);

    if (_showRun) {
      return EwuBack(
        onBack: null,
        child: FullGradientScaffold(
          appBar: const EWUmateAppBar(title: 'Advising', showBack: true),
          body: SafeArea(
            top: false,
            child: AdvisingRunView(
              courses: RunCourse.read(
                plan: {for (final code in primaryCourseOrder(_picks)) code: _picks[code]!},
                enrolled: _enrolled,
                results: _results,
                state: _state,
              ),
              names: {for (final c in _catalog) courseCodeOf(c): courseTitleOf(c)},
              state: _state,
              log: _log,
              problem: _runProblem,
              stopping: _stopping || _busy,
              onStop: _cancel,
              onClose: () => setState(() {
                _showRun = false;
                _runProblem = null;
              }),
            ),
          ),
        ),
      );
    }
    if (!_connected) return _connectPage(context);

    Widget gate(String? message, Widget child) => message == null
        ? child
        : EwuEmptyState(icon: Icons.lock_outline_rounded, title: 'Temporarily unavailable', subtitle: message);
    final choices = _choices;
    return ScreenshotGuard(
      enabled: _tabs.index == 1,
      child: FullGradientScaffold(
        appBar: EWUmateAppBar(
          title: 'Advising',
          showBack: true,
          actions: [
            _connecting
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(
                    tooltip: 'Load courses again',
                    icon: const Icon(Icons.sync_rounded),
                    onPressed: () {
                      if (_canRefresh()) _connect();
                    },
                  ),
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              onSelected: (run) => run(),
              itemBuilder: (_) => [
                PopupMenuItem(value: () => setState(() => _connected = false), child: const Text('Change portal login')),
              ],
            ),
          ],
          bottom: ewuTabBar(context, _tabs, const ['Faculty List', 'Automation']),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            controller: _tabs,
            children: [
              gate(
                lock('faculty'),
                SniperFacultyTab(
                  catalog: _catalog,
                  picks: _picks,
                  creditsDone: _credits,
                  savedLabel: _savedOnServer ? 'Saved' : null,
                  onToggle: _toggle,
                  onReorder: _reorder,
                  onSeeChoices: _seeChoices,
                ),
              ),
              gate(
                lock('automation'),
                SniperAutomationTab(
                  left: _left,
                  start: _start,
                  armed: _armed,
                  choices: choices.length,
                  clash: choices.isNotEmpty && choices.first['has_clash'] == true,
                  busy: _busy || _stopping,
                  onArm: (on) => on ? _arm() : _cancel(),
                  onPickTime: _pickTime,
                  onSeeChoices: _seeChoices,
                  onSave: _save,
                  onStartNow: _startNow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Loading again needs the password; without it the form asks.
  bool _canRefresh() {
    if (_password.text.trim().isNotEmpty) return true;
    setState(() {
      _connected = false;
      _problem = 'Type your portal password again to go on.';
    });
    return false;
  }

  Widget _connectPage(BuildContext context) {
    final c = context.ewuColors;
    return EwuFormPage(
      title: 'Advising',
      onBack: _catalog.isEmpty ? null : () => setState(() => _connected = true),
      bottom: const [],
      children: [
        EwuFieldCard(
          children: [
            Text('Connect your EWU portal', style: EwuText.title(c.textPrimary)),
            const SizedBox(height: EwuSpace.xs),
            Text('We load your credits, open courses and teachers.', style: EwuText.body(c.textSecondary)),
            const SizedBox(height: EwuSpace.md),
            EwuField(label: 'Student ID', controller: _id, keyboardType: TextInputType.datetime, action: TextInputAction.next),
            EwuField(
              label: 'Portal password',
              controller: _password,
              hint: 'Enter your password',
              obscure: !_showPassword,
              suffix: EwuPasswordEye(visible: _showPassword, onTap: () => setState(() => _showPassword = !_showPassword)),
              action: TextInputAction.done,
              onSubmitted: (_) => _connecting ? null : _connect(),
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(bottom: EwuSpace.sm),
                child: Semantics(liveRegion: true, child: Text(_problem!, style: EwuText.label(c.error, weight: FontWeight.w500))),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: EwuSpace.md),
              child: EwuPillButton(
                label: 'Load my courses',
                height: 52,
                isLoading: _connecting,
                onPressed: _connecting ? null : _connect,
              ),
            ),
          ],
        ),
        const SizedBox(height: EwuSpace.md),
        Text(
          'Your password is not saved in the browser. If you ask us to register for you, we also keep it encrypted on our server.',
          style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
        ),
      ],
    );
  }
}
