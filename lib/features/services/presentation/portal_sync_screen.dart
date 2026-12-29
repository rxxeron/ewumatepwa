import 'package:ewumate/core/utils/normalize.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/data/repos/local_first.dart';
import '../../../core/repositories/academic_data_repository.dart';
import '../../../core/services/portal_service.dart';
import '../../../core/services/telemetry_service.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/utils/course_utils.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/services/cache_service.dart';
import '../../../core/providers/academic_providers.dart';
import '../../auth/auth_providers.dart';
import '../../onboarding/data/onboarding_repository.dart';
import '../data/portal_sync_repository.dart';
import '../../attendance/portal_attendance.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/formatters.dart';
import 'portal_sync/portal_sync_views.dart';

enum PortalSyncStep { start, reading, preview, saving, done }

class PortalSyncScreen extends ConsumerStatefulWidget {
  const PortalSyncScreen({super.key});

  @override
  ConsumerState<PortalSyncScreen> createState() => _PortalSyncScreenState();
}

class _PortalSyncScreenState extends ConsumerState<PortalSyncScreen> {
  final _studentIdCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  PortalSyncStep _currentStep = PortalSyncStep.start;
  String? _errorMessage;

  // Local Credential & Semester state
  bool _rememberCredentials = false;
  List<Map<String, dynamic>> _availableSemesters = [];
  Map<String, dynamic>? _selectedSemester;
  bool _wasOnboarding = false;

  // Parts saved so far, of four.
  int _saved = 0;

  // Fetched Data from Portal
  PortalSyncResult? _portalData;
  List<Map<String, dynamic>> _azureParsedGrades = [];
  dynamic _portalAttendance;

  // User Selection Checkboxes
  bool _syncActiveSchedule = true;
  bool _syncAcademicHistory = true;
  bool _syncProfileMetadata = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileProvider).value;
    final sid = profile?.studentId;
    if (sid != null && sid.isNotEmpty) {
      _studentIdCtrl.text = sid;
    }
    if (profile?.onboardingStatus != 'completed') {
      _syncProfileMetadata = true;
      _wasOnboarding = true;
    }

    _loadSavedCredentials();
    _loadAvailableSemesters();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.portalSyncKey,
          steps: OnboardingSteps.portalSync,
        );
      }
    });
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool('portal_remember_credentials') ?? false;
      if (remember) {
        final savedId = prefs.getString('portal_local_saved_id') ?? '';
        final savedPass = await PortalPasswordStore.read() ?? '';
        if (mounted) {
          setState(() {
            _rememberCredentials = true;
            if (savedId.isNotEmpty && _studentIdCtrl.text.isEmpty) {
              _studentIdCtrl.text = savedId;
            }
            if (savedPass.isNotEmpty) {
              _passwordCtrl.text = savedPass;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('[PortalSyncScreen] Error loading saved credentials: $e');
    }
  }

  Future<void> _loadAvailableSemesters() async {
    try {
      final res = await ref.read(academicDataRepositoryProvider).semesters();
      res.sort(rowOrder('portal_semester_id', ascending: false));
      final list = List<Map<String, dynamic>>.from(res as List);
      // "Active" is the student's own current semester; the list's flag can lag behind a switch.
      final current = normSemester(await ref.read(currentSemesterCodeProvider.future));
      if (list.any((s) => normSemester('${s['code']}') == current)) {
        for (final (i, s) in list.indexed) {
          list[i] = {...s, 'is_active': normSemester('${s['code']}') == current};
        }
      }
      if (mounted && list.isNotEmpty) {
        setState(() {
          _availableSemesters = list;
          // Default to active semester, or top one
          _selectedSemester = list.firstWhere(
            (s) => s['is_active'] == true,
            orElse: () => list.first,
          );
        });
      }
    } catch (e) {
      debugPrint('[PortalSyncScreen] Error loading semesters: $e');
    }
  }

  @override
  void dispose() {
    _studentIdCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  /// Triggered from Step 1: Start Sync
  Future<void> _handleStartSync() async {
    final studentId = _studentIdCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    if (studentId.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'Enter your student ID and portal password.');
      return;
    }
    final idError = studentIdError(studentId);
    if (idError != null) {
      setState(() => _errorMessage = idError);
      return;
    }

    // Save/clear credentials locally on device according to _rememberCredentials (zero DB transmission)
    try {
      if (_rememberCredentials && !kIsWeb) {
        await ref.read(portalAttendanceServiceProvider).saveCredentials(studentId, password);
      } else {
        await ref.read(portalAttendanceServiceProvider).forgetCredentials();
      }
    } catch (e) {
      debugPrint('[PortalSyncScreen] Error saving local credentials: $e');
    }

    if (!mounted) return;
    TelemetryService.trackEvent('portal_sync_started');

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _errorMessage = null;
      _currentStep = PortalSyncStep.reading;
    });

    try {
      final Map<String, dynamic> requestPayload = {
        'student_id': studentId,
        'password': password,
      };
      if (_selectedSemester != null) {
        if (_selectedSemester!['portal_semester_id'] != null) {
          requestPayload['semester_id'] = _selectedSemester!['portal_semester_id'];
        }
        if (_selectedSemester!['code'] != null) {
          requestPayload['semester_code'] = _selectedSemester!['code'];
        }
      }

      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      final azureRes = await http.post(
        Uri.parse('${AppConfig.getAzureFunctionUrl}/api/portal_sync_student'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestPayload),
      ).timeout(const Duration(seconds: 35));

      if (azureRes.statusCode != 200) {
        String msg = 'The portal did not answer. Please try again in a minute.';
        try {
          final errBody = jsonDecode(azureRes.body);
          if (errBody is Map) {
            msg = errBody['error']?.toString() ?? errBody['message']?.toString() ?? msg;
          }
        } catch (_) {}
        throw Exception(msg);
      }

      final data = jsonDecode(azureRes.body) as Map<String, dynamic>;
      final profileMap = data['profile'] as Map<String, dynamic>? ?? {};
      final enrolledList = (data['enrolled_courses'] as List? ?? []).cast<Map<String, dynamic>>();
      final gradesList = (data['parsed_grades'] as List? ?? []).cast<Map<String, dynamic>>();

      final studentProfile = PortalStudentProfile(
        studentId: profileMap['studentId']?.toString() ?? profileMap['StudentId']?.toString() ?? studentId,
        fullName: profileMap['fullName']?.toString() ?? profileMap['FirstName']?.toString() ?? '',
        email: profileMap['email']?.toString() ?? profileMap['EmailAddress']?.toString() ?? '',
        programName: profileMap['programName']?.toString() ?? profileMap['ProgramName']?.toString() ?? '',
        programCode: profileMap['programCode']?.toString() ?? profileMap['ProgramShortName']?.toString() ?? '',
        departmentName: profileMap['departmentName']?.toString() ?? profileMap['AcademicDepartmentName']?.toString() ?? '',
        departmentCode: profileMap['departmentCode']?.toString() ?? profileMap['AcademicDepartmentShortName']?.toString() ?? '',
        admittedSemester: profileMap['admittedSemester']?.toString() ?? profileMap['StartedSemester']?.toString() ?? '',
        cgpa: (profileMap['cgpa'] as num?)?.toDouble() ?? (profileMap['CGPA'] as num?)?.toDouble() ?? 0.0,
        creditsEarned: (profileMap['creditsEarned'] as num?)?.toDouble() ?? (profileMap['CreditsCompleted'] as num?)?.toDouble() ?? 0.0,
        mentor: profileMap['mentor']?.toString() ?? '',
        mentorEmail: profileMap['mentorEmail']?.toString() ?? '',
      );

      final List<PortalEnrolledCourse> enrolledCourses = enrolledList.map((c) {
        return PortalEnrolledCourse.fromJson(c);
      }).toList();

      final semCode = data['semester_code']?.toString() ?? _selectedSemester?['code']?.toString() ?? termOn(DateTime.now());
      final semName = data['active_semester_name']?.toString() ?? _selectedSemester?['title']?.toString() ?? semesterLabel(termOn(DateTime.now()));
      final semId = (data['active_semester_id'] as num?)?.toInt() ?? (_selectedSemester?['portal_semester_id'] as num?)?.toInt() ?? 0;

      final finalResult = PortalSyncResult(
        profile: studentProfile,
        activeSemesterName: semName,
        activeSemesterId: semId,
        semesterCode: semCode,
        enrolledCourses: enrolledCourses,
        degreeAreas: [],
      );

      if (mounted) {
        setState(() {
          _portalData = finalResult;
          _azureParsedGrades = gradesList;
          _portalAttendance = data['attendance'];
          _currentStep = PortalSyncStep.preview;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _currentStep = PortalSyncStep.start;
          _errorMessage = _reason(e);
        });
      }
    }
  }

  /// The server's own words when it gave any.
  static String _reason(Object e) {
    final text = '$e'.replaceFirst('Exception: ', '');
    return '$e'.startsWith('Exception: ') && text.length < 200 ? text : AuthErrorUtils.getFriendlyMessage(e);
  }

  /// Formats courses and sessions into weekly_grid_cache
  Map<String, List<Map<String, dynamic>>> _buildWeeklyGridCache(
    List<PortalEnrolledCourse> courses,
    Map<String, String> courseNamesByCode,
  ) {
    final Map<String, List<Map<String, dynamic>>> grid = {
      'Saturday': [],
      'Sunday': [],
      'Monday': [],
      'Tuesday': [],
      'Wednesday': [],
      'Thursday': [],
      'Friday': [],
    };

    const dayMap = {
      'S': 'Sunday',
      'M': 'Monday',
      'T': 'Tuesday',
      'W': 'Wednesday',
      'R': 'Thursday',
      'F': 'Friday',
      'A': 'Saturday',
    };

    for (final item in courses) {
      final cleanCode = (item.courseCode.contains(' ') ? item.courseCode.split(' ')[0] : item.courseCode).toUpperCase().trim();
      final courseName = courseNamesByCode[cleanCode] ?? item.courseCode;

      // 1. If parsed sessions are present from Azure scraper, use them directly for 100% precision!
      if (item.sessions.isNotEmpty) {
        for (final s in item.sessions) {
          final day = s.day.trim();
          if (!grid.containsKey(day)) continue;

          final sFacultyRaw = s.faculty.trim().toUpperCase();
          final itemFacultyRaw = item.facultyInitial.trim().toUpperCase();

          String resolvedFaculty = 'TBA';
          if (sFacultyRaw.isNotEmpty && sFacultyRaw != 'NONE' && sFacultyRaw != 'NULL' && sFacultyRaw != 'TBA') {
            resolvedFaculty = sFacultyRaw;
          } else if (itemFacultyRaw.isNotEmpty && itemFacultyRaw != 'NONE' && itemFacultyRaw != 'NULL' && itemFacultyRaw != 'TBA') {
            resolvedFaculty = itemFacultyRaw;
          }

          final sFacName = s.facultyName.isNotEmpty ? s.facultyName : item.facultyName;
          final sFacEmail = s.facultyEmail.isNotEmpty ? s.facultyEmail : item.facultyEmail;

          grid[day]?.add({
            'courseCode': cleanCode,
            'course_code': cleanCode,
            'courseName': courseName,
            'course_name': courseName,
            'section': item.section,
            'startTime': s.startTime,
            'endTime': s.endTime,
            'time': '${s.startTime}-${s.endTime}',
            'room': s.room.isNotEmpty ? s.room : (item.room.isNotEmpty ? item.room : 'TBA'),
            'faculty': resolvedFaculty,
            'facultyName': sFacName,
            'faculty_name': sFacName,
            'facultyEmail': sFacEmail,
            'faculty_email': sFacEmail,
            'type': s.type,
          });
        }
        continue;
      }

      // 2. Fallback if sessions array was empty: parse timing string
      final timing = item.timing.trim();
      if (timing.isEmpty || timing.toUpperCase() == 'TBA') continue;

      final parts = timing.split(' ');
      if (parts.isEmpty) continue;

      final dayCodes = parts[0].trim();
      final timeRange = parts.sublist(1).join(' ').trim();
      final timeSplit = timeRange.split('-');
      if (timeSplit.length < 2) continue;

      final startStr = timeSplit[0].trim();
      final endStr = timeSplit[1].trim();
      final isLab = CourseUtils.isLab(startStr, endStr, cleanCode);

      final itemFacultyRaw = item.facultyInitial.trim().toUpperCase();
      final resolvedFaculty = (itemFacultyRaw.isNotEmpty && itemFacultyRaw != 'NONE' && itemFacultyRaw != 'NULL' && itemFacultyRaw != 'TBA')
          ? itemFacultyRaw
          : 'TBA';

      final classEntry = {
        'courseCode': cleanCode,
        'course_code': cleanCode,
        'courseName': courseName,
        'course_name': courseName,
        'section': item.section,
        'startTime': startStr,
        'endTime': endStr,
        'time': '$startStr-$endStr',
        'room': item.room.isNotEmpty ? item.room : 'TBA',
        'faculty': resolvedFaculty,
        'facultyName': item.facultyName,
        'faculty_name': item.facultyName,
        'facultyEmail': item.facultyEmail,
        'faculty_email': item.facultyEmail,
        'type': isLab ? 'Lab' : 'Theory',
      };

      if (dayCodes.toUpperCase() == 'ST') {
        grid['Sunday']?.add(Map.from(classEntry));
        grid['Tuesday']?.add(Map.from(classEntry));
      } else if (dayCodes.toUpperCase() == 'SR') {
        grid['Sunday']?.add(Map.from(classEntry));
        grid['Thursday']?.add(Map.from(classEntry));
      } else if (dayCodes.toUpperCase() == 'MW') {
        grid['Monday']?.add(Map.from(classEntry));
        grid['Wednesday']?.add(Map.from(classEntry));
      } else if (dayCodes.toUpperCase() == 'TR') {
        grid['Tuesday']?.add(Map.from(classEntry));
        grid['Thursday']?.add(Map.from(classEntry));
      } else if (dayCodes.toUpperCase() == 'RA') {
        grid['Thursday']?.add(Map.from(classEntry));
        grid['Saturday']?.add(Map.from(classEntry));
      } else {
        for (int i = 0; i < dayCodes.length; i++) {
          final char = dayCodes[i].toUpperCase();
          final fullDay = dayMap[char];
          if (fullDay != null && grid.containsKey(fullDay)) {
            grid[fullDay]?.add(Map.from(classEntry));
          }
        }
      }
    }

    grid.forEach((day, classes) {
      classes.sort((a, b) {
        final tA = CourseUtils.parseTimeToDouble(a['startTime'].toString());
        final tB = CourseUtils.parseTimeToDouble(b['startTime'].toString());
        return tA.compareTo(tB);
      });
    });

    return grid;
  }

  /// Triggered from Step 5: Confirm & Sync
  Future<void> _applySync() async {
    final result = _portalData;
    if (result == null) return;

    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) {
      setState(() => _errorMessage = 'Please sign in again.');
      return;
    }

    setState(() {
      _currentStep = PortalSyncStep.saving;
      _saved = 0;
      _errorMessage = null;
    });

    // The sync runs to the end even if the student leaves this screen, so nothing
    // is left half saved. Read what it needs now: `ref` stops working then.
    final container = ProviderScope.containerOf(context, listen: false);
    final portalSyncRepo = ref.read(portalSyncRepositoryProvider);
    final cache = ref.read(cacheServiceProvider);
    final attendanceSvc = ref.read(portalAttendanceServiceProvider);
    final onboardingRepo = ref.read(onboardingRepositoryProvider);

    try {
      final activeSemCode = result.semesterCode.isNotEmpty
          ? normSemester(result.semesterCode)
          : normSemester(result.activeSemesterName);

      // 1. Fetch course names
      final courseNames = await portalSyncRepo.fetchCourseNames(activeSemCode);

      // 2. Active Semester Schedule & Enrollments (Smart Diff to protect user attendance, marks, and exceptions)
      if (_syncActiveSchedule && result.enrolledCourses.isNotEmpty) {
        final activeCourses = result.enrolledCourses.where((c) => !c.isInactive).toList();
        final weeklyGrid = _buildWeeklyGridCache(activeCourses, courseNames);

        await portalSyncRepo.syncActiveSchedule(
          userId: user.id,
          activeSemCode: activeSemCode,
          activeCourses: activeCourses,
          courseNames: courseNames,
          weeklyGrid: weeklyGrid,
        );

        try {
          await cache.invalidateDashboardSchedule(user.id, activeSemCode);
          container.invalidate(academicStateProvider);
          container.invalidate(currentSemesterCodeProvider);
        } catch (_) {}
      }

      if (mounted) setState(() => _saved = 1);

      // 3. Academic History & Grades
      if (_syncAcademicHistory && _azureParsedGrades.isNotEmpty) {
        await portalSyncRepo.syncAcademicHistory(
          userId: user.id,
          parsedGrades: _azureParsedGrades,
        );
      }

      // Class attendance from the portal, unless the student marks it by hand
      try {
        final mode = await attendanceSvc.mode();
        if (mode != AttendanceMode.manual && _portalAttendance != null) {
          final r = await attendanceSvc.apply(_portalAttendance);
          if (r.courses > 0 && mode == null) await attendanceSvc.setMode(AttendanceMode.portal);
        }
      } catch (e) {
        debugPrint('[PortalSyncScreen] Attendance import skipped: $e');
      }

      if (mounted) setState(() => _saved = 2);

      // 4. Profile Metadata Update with 4-Tier Program Resolution
      if (_syncProfileMetadata) {
        await portalSyncRepo.syncProfileMetadata(
          userId: user.id,
          profile: result.profile,
        );
      } else {
        await portalSyncRepo.markOnboardingCompleted(user.id);
      }

      if (mounted) setState(() => _saved = 3);

      try {
        await onboardingRepo.recalculateStats(activeSemCode);
      } catch (_) {}

      container.invalidate(profileProvider);

      TelemetryService.trackEvent(
        'portal_sync_completed',
        properties: {
          'enrolled_count': _portalData?.enrolledCourses.length ?? 0,
        },
      );

      if (mounted) {
        setState(() {
          _currentStep = PortalSyncStep.done;
        });
      }
    } catch (e, st) {
      TelemetryService.trackEvent(
        'portal_sync_failed',
        properties: {'reason': e.toString()},
      );
      TelemetryService.recordError(e, st, context: 'portal_sync');
      if (mounted) {
        setState(() {
          _currentStep = PortalSyncStep.preview;
          _errorMessage = _reason(e);
        });
      }
    }
  }

  void _backToStart() => setState(() {
        _currentStep = PortalSyncStep.start;
        _errorMessage = null;
      });

  @override
  Widget build(BuildContext context) {
    final step = _currentStep;
    return EwuBack(
      // Going back from the preview is one step, not out of the page.
      onBack: step == PortalSyncStep.preview ? _backToStart : null,
      child: switch (step) {
        PortalSyncStep.start => PortalSyncStartView(
            studentId: _studentIdCtrl,
            password: _passwordCtrl,
            problem: _errorMessage,
            semesters: _availableSemesters,
            semester: _selectedSemester,
            onSemester: (s) => setState(() => _selectedSemester = s),
            remember: kIsWeb ? null : _rememberCredentials,
            onRemember: (v) => setState(() => _rememberCredentials = v),
            onStart: _handleStartSync,
          ),
        PortalSyncStep.reading || PortalSyncStep.saving => FullGradientScaffold(
            appBar: const EWUmateAppBar(title: 'Portal Sync', showBack: true),
            body: step == PortalSyncStep.reading
                ? const PortalSyncBusyView(title: 'Reading your portal', text: 'This can take half a minute.')
                : PortalSyncBusyView(title: 'Saving to your app', text: 'Almost done.', progress: (_saved + 1) / 4),
          ),
        PortalSyncStep.preview => PortalSyncPreviewView(
            result: _portalData!,
            grades: _azureParsedGrades,
            timetable: _syncActiveSchedule,
            onTimetable: (v) => setState(() => _syncActiveSchedule = v),
            history: _syncAcademicHistory,
            onHistory: (v) => setState(() => _syncAcademicHistory = v),
            problem: _errorMessage,
            onSave: _applySync,
            onBack: _backToStart,
          ),
        PortalSyncStep.done => PortalSyncDoneView(
            courses: _syncActiveSchedule ? _portalData?.enrolledCourses.where((c) => !c.isInactive).length : null,
            grades: _syncAcademicHistory ? _azureParsedGrades.length : null,
            firstTime: _wasOnboarding,
            onHome: () => context.go('/dashboard'),
            onAgain: _backToStart,
          ),
      },
    );
  }
}
