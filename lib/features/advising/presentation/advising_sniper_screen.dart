import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/feature_flag_provider.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_badge.dart';
import '../../../core/widgets/screenshot_guard.dart';
import '../../../core/services/advising_sniper_service.dart';
import '../../../core/services/telemetry_service.dart';
import '../../../core/services/saved_password_cleanup.dart';
import '../../auth/auth_providers.dart';
import '../advising_time.dart';
import 'widgets/sniper/sniper_automation_tab.dart';
import 'widgets/sniper/sniper_combinations.dart';
import 'widgets/sniper/sniper_faculty_tab.dart';

class AdvisingSniperScreen extends ConsumerStatefulWidget {
  const AdvisingSniperScreen({super.key});

  @override
  ConsumerState<AdvisingSniperScreen> createState() => _AdvisingSniperScreenState();
}

class _AdvisingSniperScreenState extends ConsumerState<AdvisingSniperScreen>
    with SingleTickerProviderStateMixin {
  static const String _prefsKey = advisingPlanKey;

  TabController? _tabController;
  TabController get _tabs => _tabController ??= TabController(length: 2, vsync: this);

  final TextEditingController _studentIdController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isConnected = false;
  bool _isLoggingIn = false;
  bool _isSavingToCloud = false;
  String? _loginError;

  Map<String, dynamic> _portalProfile = {};
  double _creditsCompleted = 0.0;
  String _studentName = '';

  List<Map<String, dynamic>> _catalogCourses = [];
  String _searchQuery = '';
  bool _showSelectedOnly = false;
  Map<String, List<Map<String, dynamic>>> _coursePreferences = {};

  /// The time the student set, in Bangladesh time; null until they set one.
  DateTime? _advisingStartTime;
  bool get _startIsAhead => _advisingStartTime?.isAfter(bdtNow()) ?? false;
  String? get _startText => _advisingStartTime == null ? null : bdtIso(_advisingStartTime!);
  String _countdownString = 'No advising time set';
  Timer? _countdownTimer;

  String? _activeJobId;
  String _jobState = 'IDLE';
  bool _autoAdvisingOptIn = false;
  List<String> _consoleLogs = [];
  Map<String, dynamic> _enrolledResults = {};
  final Map<String, dynamic> _courseResults = {};
  bool _isSavedOffline = false;
  bool _isSavedToCloud = false;

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// The password is never kept in the browser, so after a reload it may have
  /// to be typed again. The chosen courses stay.
  void _askForPassword() {
    setState(() {
      _isConnected = false;
      _loginError = 'Enter your portal password again. Your chosen courses are still saved.';
    });
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTabChanged);
    _startCountdown();
    _loadInitialData();
  }

  @override
  void dispose() {
    _tabController?.removeListener(_onTabChanged);
    _tabController?.dispose();
    _countdownTimer?.cancel();
    _studentIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    await _loadOfflineData();
    await _loadFromCloud();
  }

  Future<void> _loadOfflineData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (!mounted) return;
        setState(() {
          _studentIdController.text = (data['student_id'] ?? '').toString();
          _portalProfile = Map<String, dynamic>.from(data['portal_profile'] ?? {});
          _creditsCompleted = (_portalProfile['CreditsCompleted'] as num?)?.toDouble() ??
              (data['credits_completed'] as num?)?.toDouble() ??
              0.0;
          _studentName = (_portalProfile['StudentName'] ??
                  _portalProfile['Name'] ??
                  data['student_name'] ??
                  '')
              .toString();

          if (data['catalog_courses'] is List) {
            _catalogCourses = List<Map<String, dynamic>>.from(
              (data['catalog_courses'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
            );
          }

          if (data['course_preferences'] is Map) {
            final rawPrefs = data['course_preferences'] as Map<String, dynamic>;
            _coursePreferences = rawPrefs.map(
              (k, v) => MapEntry(
                k,
                List<Map<String, dynamic>>.from(
                  (v as List).map((e) => Map<String, dynamic>.from(e as Map)),
                ),
              ),
            );
          }

          _advisingStartTime = readAdvisingStart(data['scheduled_time']);
          _activeJobId = data['active_job_id']?.toString();
          _autoAdvisingOptIn = data['auto_advising_opt_in'] == true && _advisingStartTime != null;
          _isConnected = _catalogCourses.isNotEmpty || _studentIdController.text.isNotEmpty;
          _isSavedOffline = true;
        });
        return;
      }

      final profile = ref.read(profileProvider).value;
      if (profile?.studentId != null && _studentIdController.text.isEmpty) {
        setState(() => _studentIdController.text = profile!.studentId!);
      }
    } catch (_) {}
  }

  Future<void> _loadFromCloud() async {
    try {
      final service = ref.read(advisingSniperServiceProvider);
      final res = await service.loadSniperConfig(
        studentId: _studentIdController.text.trim().isNotEmpty
            ? _studentIdController.text.trim()
            : null,
      );
      if (res['found'] == true && res['job'] is Map && mounted) {
        final job = Map<String, dynamic>.from(res['job'] as Map);
        setState(() {
          if ((job['student_id'] ?? '').toString().isNotEmpty) {
            _studentIdController.text = job['student_id'].toString();
          }
          if ((job['portal_password'] ?? '').toString().isNotEmpty) {
            _passwordController.text = job['portal_password'].toString();
          }
          if (job['credits_completed'] != null) {
            _creditsCompleted = (job['credits_completed'] as num).toDouble();
          }
          _advisingStartTime = readAdvisingStart(job['scheduled_time']) ?? _advisingStartTime;
          if (job['course_preferences'] is Map &&
              (job['course_preferences'] as Map).isNotEmpty &&
              _coursePreferences.isEmpty) {
            final rawPrefs = Map<String, dynamic>.from(job['course_preferences'] as Map);
            final unordered = rawPrefs.map(
              (k, v) => MapEntry(
                k,
                List<Map<String, dynamic>>.from(
                  (v as List).map((e) => Map<String, dynamic>.from(e as Map)),
                ),
              ),
            );
            // Restore course priority order from combinations[0].courses (jsonb arrays preserve order)
            final combosList = job['combinations'] is List ? job['combinations'] as List : const [];
            if (combosList.isNotEmpty && combosList.first is Map && (combosList.first as Map)['courses'] is List) {
              final ordered = <String, List<Map<String, dynamic>>>{};
              for (final c in (combosList.first as Map)['courses'] as List) {
                final code = ((c as Map)['course_code'] ?? '').toString().trim().toUpperCase();
                if (unordered.containsKey(code) && !ordered.containsKey(code)) {
                  ordered[code] = unordered[code]!;
                }
              }
              for (final entry in unordered.entries) {
                ordered.putIfAbsent(entry.key, () => entry.value);
              }
              _coursePreferences = ordered;
            } else {
              _coursePreferences = unordered;
            }
          }
          _activeJobId = job['id']?.toString();
          _jobState = (job['state'] ?? _jobState).toString();
          // A plan still waiting for a time that has passed was never run and never will be.
          if ((_jobState == 'ARMED' || _jobState == 'DORMANT_STEALTH') &&
              readAdvisingStart(job['scheduled_time'], now: bdtNow().subtract(const Duration(minutes: 5))) == null) {
            _jobState = 'SAVED';
          }
          _autoAdvisingOptIn = _jobState == 'ARMED' || _jobState == 'DORMANT_STEALTH' || _jobState == 'BURST_ACTIVE';
          if (job['enrolled'] is Map) {
            _enrolledResults = Map<String, dynamic>.from(job['enrolled'] as Map);
          }
          if (job['logs'] is List) {
            _consoleLogs = List<String>.from(job['logs'] as List);
          }
          _isSavedToCloud = true;
          if (_studentIdController.text.isNotEmpty && _catalogCourses.isNotEmpty) {
            _isConnected = true;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _saveOfflineData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'student_id': _studentIdController.text.trim(),
        'portal_profile': _portalProfile,
        'credits_completed': _creditsCompleted,
        'student_name': _studentName,
        'catalog_courses': _catalogCourses,
        'course_preferences': _coursePreferences,
        'scheduled_time': _startText,
        'auto_advising_opt_in': _autoAdvisingOptIn,
        'active_job_id': _activeJobId,
        'saved_at': DateTime.now().toIso8601String(),
      };
      await prefs.setString(_prefsKey, jsonEncode(payload));
      if (mounted) setState(() => _isSavedOffline = true);
    } catch (_) {}
  }

  Future<void> _saveToCloud({bool showFeedback = true}) async {
    final sid = _studentIdController.text.trim();
    final pwd = _passwordController.text.trim();
    if (sid.isEmpty || pwd.isEmpty) {
      if (showFeedback && mounted) _askForPassword();
      return;
    }

    if (_autoAdvisingOptIn && _startIsAhead && _coursePreferences.isNotEmpty) {
      await _launchAdvising(manual: false);
      return;
    }

    setState(() => _isSavingToCloud = true);
    try {
      final combos = buildRankedCombinations(_coursePreferences);
      final res = await ref.read(advisingSniperServiceProvider).saveSniperConfig(
            studentId: sid,
            password: pwd,
            coursePreferences: _coursePreferences,
            combinations: combos,
            scheduledTime: _startText,
            creditsCompleted: _creditsCompleted,
          );
      if (!mounted) return;
      setState(() {
        _activeJobId = res['job_id']?.toString() ?? _activeJobId;
        _isSavedToCloud = true;
        _isSavingToCloud = false;
        if (_jobState == 'IDLE') _jobState = 'SAVED';
      });
      await _saveOfflineData();
      TelemetryService.trackEvent(
        'advising_sniper_saved',
        properties: {'courses_count': _coursePreferences.length, 'combos_count': combos.length},
      );
      if (showFeedback) {
        HapticFeedback.mediumImpact();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved ${combos.length} combination(s).${_startIsAhead ? '' : ' Set your advising time before you turn on automated advising.'}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingToCloud = false);
      if (showFeedback) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cloud save failed: ${e.toString().replaceFirst("Exception: ", "")}')),
        );
      }
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final diff = _advisingStartTime?.difference(bdtNow());
      if (diff == null) {
        if (_countdownString != 'No advising time set') setState(() => _countdownString = 'No advising time set');
      } else if (diff.isNegative) {
        setState(() => _countdownString = 'ADVISING WINDOW ACTIVE');
      } else {
        final d = diff.inDays;
        final h = (diff.inHours % 24).toString().padLeft(2, '0');
        final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
        final s = (diff.inSeconds % 60).toString().padLeft(2, '0');
        setState(() => _countdownString = d > 0 ? 'T - ${d}d $h:$m:$s' : 'T - $h:$m:$s');
      }
    });
  }

  Future<void> _connectAndFetchPortal() async {
    final sid = _studentIdController.text.trim();
    final pwd = _passwordController.text.trim();
    if (sid.isEmpty || pwd.isEmpty) {
      setState(() => _loginError = 'Please enter both Student ID and Portal Password.');
      return;
    }

    setState(() {
      _isLoggingIn = true;
      _loginError = null;
    });

    try {
      final res = await ref.read(advisingSniperServiceProvider).loginAndFetchPortal(
            studentId: sid,
            password: pwd,
          );
      final profile = Map<String, dynamic>.from(res['profile'] ?? {});
      final credits = (profile['CreditsCompleted'] as num?)?.toDouble() ?? 0.0;
      final name = (profile['StudentName'] ?? profile['Name'] ?? sid).toString();
      final courses = ((res['courses'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

      if (!mounted) return;
      setState(() {
        _portalProfile = profile;
        _creditsCompleted = credits;
        _studentName = name;
        _catalogCourses = courses;
        _isConnected = true;
        _isLoggingIn = false;
      });
      await _saveOfflineData();

      if (mounted) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Pulled ${courses.length} courses & ${credits.toStringAsFixed(1)} Cr from Portal')),
        );
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        setState(() {
          _isLoggingIn = false;
          _loginError = msg;
        });
        if (_isConnected) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Re-sync failed: $msg')),
          );
        }
      }
    }
  }

  void _toggleSectionPreference(String courseCode, Map<String, dynamic> sec) {
    final code = courseCode.trim().toUpperCase();
    final secNum = sec['section'].toString().trim();
    final list = List<Map<String, dynamic>>.from(_coursePreferences[code] ?? []);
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
      _coursePreferences.remove(code);
    } else {
      _coursePreferences[code] = list;
    }

    // Auto-sync paired Theory <-> Lab
    final pairedCode = code.endsWith(' LAB') ? code.replaceAll(' LAB', '').trim() : '$code LAB';
    final pairedCourse = _catalogCourses.firstWhere(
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
        _coursePreferences.remove(pairedCode);
      } else {
        _coursePreferences[pairedCode] = synced;
      }
    }

    setState(() {});
    _saveOfflineData();
    HapticFeedback.selectionClick();
  }

  void _reorderCoursePreferences(List<String> newPrimaryOrder) {
    final reordered = <String, List<Map<String, dynamic>>>{};
    for (final code in newPrimaryOrder) {
      if (_coursePreferences.containsKey(code)) {
        reordered[code] = _coursePreferences[code]!;
      }
      final labCode = '$code LAB';
      if (_coursePreferences.containsKey(labCode)) {
        reordered[labCode] = _coursePreferences[labCode]!;
      }
    }
    for (final entry in _coursePreferences.entries) {
      reordered.putIfAbsent(entry.key, () => entry.value);
    }
    setState(() => _coursePreferences = reordered);
    _saveOfflineData();
    HapticFeedback.selectionClick();
  }

  Future<void> _launchAdvising({required bool manual}) async {
    final sid = _studentIdController.text.trim();
    final pwd = _passwordController.text.trim();
    // Nothing starts, so the switch must not stay on.
    void stop() {
      if (!manual && _autoAdvisingOptIn && _jobState != 'BURST_ACTIVE') setState(() => _autoAdvisingOptIn = false);
    }

    if (_coursePreferences.isEmpty) {
      stop();
      _say('Choose at least one course first.');
      return;
    }
    if (sid.isEmpty || pwd.isEmpty) {
      stop();
      _askForPassword();
      return;
    }
    if (!manual && !_startIsAhead) {
      stop();
      _say('Set your advising date and time first.');
      return;
    }

    final combos = buildRankedCombinations(_coursePreferences);
    setState(() {
      _jobState = manual ? 'BURST_ACTIVE' : 'ARMING';
      _consoleLogs.add(
        manual
            ? '[MANUAL] Starting immediate registration across ${combos.length} combination(s)...'
            : '[INIT] Saving & arming ${combos.length} combination(s) for $sid...',
      );
    });

    try {
      final svc = ref.read(advisingSniperServiceProvider);
      final res = manual
          ? await svc.startManualAdvising(
              studentId: sid,
              password: pwd,
              coursePreferences: _coursePreferences,
              combinations: combos,
              scheduledTime: _startText,
              creditsCompleted: _creditsCompleted,
            )
          : await svc.armTieredSniper(
              studentId: sid,
              password: pwd,
              coursePreferences: _coursePreferences,
              combinations: combos,
              scheduledTime: _startText,
              creditsCompleted: _creditsCompleted,
            );

      if (!mounted) return;
      final jobId = res['job_id'] as String;
      setState(() {
        _activeJobId = jobId;
        _jobState = res['status'] ?? res['state'] ?? (manual ? 'BURST_ACTIVE' : 'ARMED');
        _isSavedToCloud = true;
        _consoleLogs.add('[ACTIVE] Job $jobId stored in DB ($_jobState).');
      });
      await _saveOfflineData();
      TelemetryService.trackEvent(
        manual ? 'advising_sniper_manual_started' : 'advising_sniper_armed',
        properties: {'courses_count': _coursePreferences.length, 'combos_count': combos.length, 'state': _jobState},
      );
      HapticFeedback.heavyImpact();
    } catch (e) {
      if (!mounted) return;
      final reason = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _jobState = 'FAILED';
        if (!manual) _autoAdvisingOptIn = false;
        _consoleLogs.add('[ERROR] $reason');
      });
      _say(reason);
    }
  }

  Future<void> _cancelAutoAdvising() async {
    if (_activeJobId == null) return;
    try {
      await ref.read(advisingSniperServiceProvider).cancelJob(_activeJobId!);
      if (!mounted) return;
      setState(() {
        _jobState = 'CANCELLED';
        _consoleLogs.add('[USER] Automated advising cancelled.');
      });
      await _saveOfflineData();
      TelemetryService.trackEvent('advising_sniper_cancelled');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cancel error: $e')));
      }
    }
  }

  /// Lets the student set their own advising time. Returns whether one was set.
  Future<bool> _pickAdvisingDateTime() async {
    final now = bdtNow();
    final from = _startIsAhead ? _advisingStartTime! : now.add(const Duration(days: 1));
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: from,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
      helpText: 'Your advising date',
    );
    if (pickedDate == null || !mounted) return false;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _startIsAhead ? TimeOfDay.fromDateTime(_advisingStartTime!) : const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Your advising time (Bangladesh)',
    );
    if (pickedTime == null || !mounted) return false;
    final picked =
        DateTime(pickedDate.year, pickedDate.month, pickedDate.day, pickedTime.hour, pickedTime.minute);
    if (!picked.isAfter(bdtNow())) {
      _say('That time has passed. Choose one that is still ahead.');
      return false;
    }
    setState(() => _advisingStartTime = picked);
    await _saveOfflineData();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final combos = _coursePreferences.isEmpty
        ? const <Map<String, dynamic>>[]
        : buildRankedCombinations(_coursePreferences);

    final locks = ref.watch(screenLocksProvider).asData?.value;
    final authUser = Supabase.instance.client.auth.currentUser;
    final userIds = <String?>[
      authUser?.id,
      authUser?.email,
      ref.watch(profileProvider).asData?.value?.studentId,
      _studentIdController.text.trim(),
    ];
    final facultyLockMsg = locks?.lockedMessageFor('/advising-sniper/faculty', userIdentifiers: userIds);
    final automationLockMsg = locks?.lockedMessageFor('/advising-sniper/automation', userIdentifiers: userIds);

    void redirectLockedTab(String msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
      context.go('/dashboard');
    }

    if (facultyLockMsg != null && automationLockMsg != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => redirectLockedTab(facultyLockMsg));
    } else if (_tabs.index == 0 && facultyLockMsg != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tabs.animateTo(1);
      });
    } else if (_tabs.index == 1 && automationLockMsg != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => redirectLockedTab(automationLockMsg));
    }

    return ScreenshotGuard(
      enabled: _isConnected && _tabs.index == 1,
      child: FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: 'Advising & Faculty Prefs',
        showBack: true,
        actions: [
          if (_isConnected)
            IconButton(
              tooltip: 'Re-sync Portal & Credits',
              icon: _isLoggingIn
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: colors.accent),
                    )
                  : const Icon(Icons.sync_rounded),
              onPressed: _isLoggingIn ? null : _connectAndFetchPortal,
            ),
          if (_isConnected)
            IconButton(
              tooltip: 'Switch Account',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () => setState(() => _isConnected = false),
            ),
        ],
      ),
      body: !_isConnected
          ? _buildPortalLoginView(colors)
          : Column(
              children: [
                _buildProfileCreditsBanner(colors),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: EwuSpace.md, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.surfaceRaised.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(EwuRadius.chip),
                    border: Border.all(color: colors.borderSubtle),
                  ),
                  child: TabBar(
                    controller: _tabs,
                    onTap: (index) {
                      if (index == 0 && facultyLockMsg != null) {
                        redirectLockedTab(facultyLockMsg);
                      } else if (index == 1 && automationLockMsg != null) {
                        redirectLockedTab(automationLockMsg);
                      }
                    },
                    indicator: BoxDecoration(
                      color: colors.accent,
                      borderRadius: BorderRadius.circular(EwuRadius.chip),
                    ),
                    indicatorSize: TabBarIndicatorSize.tab,
                    labelColor: colors.surface,
                    unselectedLabelColor: colors.textSecondary,
                    labelStyle: GoogleFonts.sora(fontWeight: FontWeight.bold, fontSize: 13),
                    dividerColor: Colors.transparent,
                    tabs: [
                      Tab(
                        text: 'Faculty List',
                        icon: Icon(facultyLockMsg != null ? Icons.lock_rounded : Icons.school_rounded, size: 18),
                      ),
                      Tab(
                        text: 'Automation',
                        icon: Icon(automationLockMsg != null ? Icons.lock_rounded : Icons.rocket_launch_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      SniperFacultyTab(
                        catalogCourses: _catalogCourses,
                        coursePreferences: _coursePreferences,
                        searchQuery: _searchQuery,
                        showSelectedOnly: _showSelectedOnly,
                        combosCount: combos.length,
                        isSavingToCloud: _isSavingToCloud,
                        onSearchChanged: (v) => setState(() => _searchQuery = v),
                        onSelectedOnlyChanged: (v) => setState(() => _showSelectedOnly = v),
                        onToggleSection: _toggleSectionPreference,
                        onReorderCourses: _reorderCoursePreferences,
                        onViewCombos: () => showCombinationsPreviewSheet(context, combos),
                        onSaveAndAutomate: () async {
                          await _saveToCloud(showFeedback: true);
                          if (mounted) _tabs.animateTo(1);
                        },
                      ),
                      SniperAutomationTab(
                        jobState: _jobState,
                        autoAdvisingOptIn: _autoAdvisingOptIn,
                        countdownString: _countdownString,
                        advisingStartTime: _advisingStartTime,
                        combosCount: combos.length,
                        isSavingToCloud: _isSavingToCloud,
                        enrolledResults: _enrolledResults,
                        courseResults: _courseResults,
                        consoleLogs: _consoleLogs,
                        onToggleAutoOptIn: (val) async {
                          // The time is the student's own: without one there is nothing to wait for.
                          if (val && !_startIsAhead && !await _pickAdvisingDateTime()) return;
                          if (!mounted) return;
                          setState(() => _autoAdvisingOptIn = val);
                          if (val) {
                            await _launchAdvising(manual: false);
                          } else {
                            if (_activeJobId != null) {
                              await _cancelAutoAdvising();
                            } else {
                              await _saveOfflineData();
                            }
                          }
                        },
                        onPickDateTime: () async {
                          final set = await _pickAdvisingDateTime();
                          if (set && _autoAdvisingOptIn) {
                            await _launchAdvising(manual: false);
                          }
                        },
                        onViewCombos: () => showCombinationsPreviewSheet(context, combos),
                        onSaveToDb: () => _saveToCloud(showFeedback: true),
                        onStartManual: () => _launchAdvising(manual: true),
                        onCancel: _cancelAutoAdvising,
                      ),
                    ],
                  ),
                ),
              ],
            ),
      ),
    );
  }

  Widget _buildPortalLoginView(EwuColors colors) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(EwuSpace.lg),
      child: Container(
        padding: const EdgeInsets.all(EwuSpace.lg),
        decoration: BoxDecoration(
          color: colors.surfaceRaised.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(EwuRadius.card),
          border: Border.all(color: colors.accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.school_rounded, color: colors.accent, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Connect EWU Portal',
                        style: GoogleFonts.sora(color: colors.textPrimary, fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                      Text('Pulls completed credits, courses & faculties', style: EwuText.caption(colors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _studentIdController,
              style: TextStyle(color: colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Student ID (e.g. 2023-1-60-001)',
                labelStyle: TextStyle(color: colors.textSecondary),
                prefixIcon: Icon(Icons.badge_outlined, color: colors.accent),
                filled: true,
                fillColor: colors.surface.withValues(alpha: 0.6),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              style: TextStyle(color: colors.textPrimary),
              decoration: InputDecoration(
                labelText: 'EWU Portal Password',
                labelStyle: TextStyle(color: colors.textSecondary),
                prefixIcon: Icon(Icons.lock_outline_rounded, color: colors.accent),
                filled: true,
                fillColor: colors.surface.withValues(alpha: 0.6),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
                suffixIcon: IconButton(
                  icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: colors.textMuted),
                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            if (_loginError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.error.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(EwuRadius.chip),
                  border: Border.all(color: colors.error.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: colors.error, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_loginError!, style: EwuText.caption(colors.error))),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                icon: _isLoggingIn
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : const Icon(Icons.cloud_download_rounded),
                label: Text(
                  _isLoggingIn ? 'Connecting to portal.ewubd.edu...' : 'Pull Courses & Credits',
                  style: GoogleFonts.sora(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: colors.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
                ),
                onPressed: _isLoggingIn ? null : _connectAndFetchPortal,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.lock_person_rounded, color: colors.success, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Pulling courses does not store your login. Saving or arming a plan does (password encrypted), so the server can register for you.',
                    style: EwuText.caption(colors.textMuted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCreditsBanner(EwuColors colors) {
    final sid = _studentIdController.text.trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(EwuSpace.md, EwuSpace.xs, EwuSpace.md, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(EwuRadius.card),
        border: Border.all(color: colors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: colors.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Icon(Icons.person_pin_rounded, color: colors.accent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _studentName.isNotEmpty ? '$_studentName ($sid)' : sid,
                  style: GoogleFonts.sora(color: colors.textPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Portal Credits: ${_creditsCompleted.toStringAsFixed(1)} Cr • ${_catalogCourses.length} Courses',
                  style: EwuText.caption(colors.accent),
                ),
              ],
            ),
          ),
          if (_isSavedToCloud)
            EwuBadge(label: 'Cloud Synced', icon: Icons.cloud_done_rounded, color: colors.success)
          else if (_isSavedOffline)
            EwuBadge(label: 'Saved Local', icon: Icons.offline_pin_rounded, color: colors.accentSecondary),
        ],
      ),
    );
  }
}
