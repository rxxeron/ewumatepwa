import '../../../core/utils/course_utils.dart';
import 'dart:async';
import '../../../core/widgets/app_feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/error_utils.dart';
import '../../../core/repositories/task_repository.dart';
import '../../dashboard/dashboard_logic.dart';
import '../../dashboard/dashboard_repository.dart';
import '../../dashboard/exception_repository.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/animations/skeleton_loader.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/providers/academic_providers.dart';
import '../../../core/repositories/profile_repository.dart';
import '../../../core/data/data_providers.dart';
import '../../../core/data/repos/local_queries.dart';
import '../../../core/data/sync/scope_catalog.dart';
import 'widgets/pending_events_tab.dart';
import 'widgets/add_manual_class_sheet.dart';
import 'widgets/cancel_class_sheet.dart';
import 'widgets/schedule_upcoming_tab.dart';
import 'widgets/schedule_past_tab.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/constants/onboarding_steps.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../advising/advising_routes.dart';
import 'widgets/schedule_week_tab.dart';
import '../../../core/widgets/ewu_campus.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  final ExceptionRepository _exceptionRepo = ExceptionRepository();
  List<Map<String, dynamic>> _twoWeekSchedule = [];
  List<Map<String, dynamic>> _pendingActions = [];
  List<Map<String, String>> _enrolledCourses = [];
  bool _loading = true;
  String? _semesterCode;
  DateTime _selectedScheduleDate = DateTime.now();
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadData();
    // Reload from local data when the user's schedule rows change (sync or an edit) — no polling.
    final db = ref.read(appDatabaseProvider);
    _dataChanges = (db.select(db.syncedRows)
          ..where((t) => t.tbl.isIn(const ['user_semester_states', 'schedule_exceptions', 'enrollments'])))
        .watch()
        .skip(1)
        .listen((_) {
      _refreshTimer?.cancel();
      _refreshTimer = Timer(const Duration(milliseconds: 400), () {
        if (mounted) _loadData();
      });
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.scheduleKey,
          steps: OnboardingSteps.schedule,
        );
      }
    });
  }

  StreamSubscription<dynamic>? _dataChanges;

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _dataChanges?.cancel();
    super.dispose();
  }

  void _loadData() async {
    final sem = _semesterCode;
    if (sem != null) _loadDataForSemester(sem);
  }

  /// Kept for call sites: the dashboard now re-derives itself from local rows
  /// whenever they change, so there is no separate cache to refresh.
  Future<void> _invalidateDashboardCache() async {}


  @override
  Widget build(BuildContext context) {
    final currentSemAsync = ref.watch(currentSemesterCodeProvider);
    final userTasks = ref.watch(allTasksStreamProvider).value ?? [];
    final profile = ref.watch(userProfileProvider).value;

    return currentSemAsync.when(
      data: (semCode) {
        if (semCode == null) {
          return FullGradientScaffold(
            body: Center(
              child: Text(
                'No active semester found.',
                style: GoogleFonts.inter(color: context.ewuColors.textSecondary, fontSize: 14),
              ),
            ),
          );
        }
        
        final track = profile?.track; // Use track hint
        
        return DefaultTabController(
          length: 4,
          child: FullGradientScaffold(
            appBar: EWUmateAppBar(
              title: "Manage Schedule",
              actions: [
                IconButton(
                  tooltip: "Add Class",
                  icon: Icon(Icons.add_rounded, color: context.ewuColors.accent),
                  onPressed: () => _showAddClassModal(semCode),
                ),
                IconButton(
                  tooltip: "Sync Routine from Portal",
                  icon: Icon(Icons.cloud_sync_rounded, color: context.ewuColors.accent),
                  onPressed: () async {
                    await context.push(AdvisingHub.tab(AdvisingHubTab.portal));
                    if (!mounted) return;
                    ref.invalidate(currentSemesterCodeProvider);
                    if (_semesterCode != null) {
                      _loadDataForSemester(_semesterCode!);
                    }
                  },
                ),
              ],
              bottom: TabBar(
                // Four names: they scroll when large text makes them wider than the phone.
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                indicatorColor: context.ewuColors.accent,
                indicatorWeight: 3,
                labelColor: context.ewuColors.accent,
                unselectedLabelColor: context.ewuColors.textSecondary,
                labelStyle: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
                unselectedLabelStyle: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                tabs: const [
                  Tab(text: "Upcoming"),
                  Tab(text: "Week"),
                  Tab(text: "Past 7 Days"),
                  Tab(text: "Pending Events"),
                ],
              ),
            ),
            body: EwuRefresh(
              onRefresh: () async {
                ref.invalidate(currentSemesterCodeProvider);
                if (_semesterCode != null) {
                  await _loadDataForSemester(_semesterCode!);
                }
              },
              child: FutureBuilder(
                future: _loadDataForSemester(semCode, track: track),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting && _loading) {
                    return const ListViewSkeleton(itemCount: 5, itemHeight: 84);
                  }
  
                  return TabBarView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      ScheduleUpcomingTab(
                        semCode: semCode,
                        allTasks: userTasks,
                        twoWeekSchedule: _twoWeekSchedule,
                        selectedScheduleDate: _selectedScheduleDate,
                        onDateSelected: (day) {
                          setState(() {
                            _selectedScheduleDate = day;
                          });
                        },
                        onSyncRoutine: () async {
                          await context.push(AdvisingHub.tab(AdvisingHubTab.portal));
                    if (!mounted) return;
                          ref.invalidate(currentSemesterCodeProvider);
                          if (_semesterCode != null) {
                            _loadDataForSemester(_semesterCode!);
                          }
                        },
                        onDeleteClass: _showDeleteDialog,
                        onCancelClass: _showCancelDialog,
                      ),
                      ScheduleWeekTab(
                        days: _twoWeekSchedule,
                        allTasks: userTasks,
                        onDeleteClass: _showDeleteDialog,
                        onCancelClass: _showCancelDialog,
                      ),
                      SchedulePastTab(
                        twoWeekSchedule: _twoWeekSchedule,
                        allTasks: userTasks,
                        onDeleteClass: _showDeleteDialog,
                        onCancelClass: _showCancelDialog,
                      ),
                      _buildPendingActionsTab(),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
      loading: () => const FullGradientScaffold(
        body: SafeArea(child: ListViewSkeleton(itemCount: 5, itemHeight: 84)),
      ),
      error: (e, _) => FullGradientScaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Text(
              AuthErrorUtils.getFriendlyMessage(e),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(color: context.ewuColors.error, fontSize: 14),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _loadDataForSemester(String semCode, {String? track}) async {
    if (!mounted) return;
    _semesterCode = semCode;
    
    try {
      final supabase = Supabase.instance.client;
      final user = supabase.auth.currentUser;
      if (user != null) {
        final repo = ref.read(dashboardRepositoryProvider);

        final List<Map<String, String>> courseData = [];
        final Set<String> seenCodes = {};

        final db = ref.read(appDatabaseProvider);
        final grid = await LocalQueries(db).weeklyGrid(user.id, semCode);
        
        for (final dayClasses in grid.values) {
          if (dayClasses is List) {
            for (final c in dayClasses) {
              final code = (c['courseCode'] ?? c['course_code'] ?? '').toString().toUpperCase();
              if (code.isNotEmpty && !seenCodes.contains(code)) {
                seenCodes.add(code);
                courseData.add({
                  'code': code,
                  'name': (c['courseName'] ?? c['course_name'] ?? '').toString(),
                  'faculty': (c['faculty'] ?? '').toString(),
                  'room': (c['room'] ?? c['room_number'] ?? '').toString(),
                });
              }
            }
          }
        }

        if (courseData.isEmpty) {
          final sem = normSemester(semCode);
          final enrollments = await db.getRows('enrollments', semester: sem);
          final marks = await db.getRows('semester_course_marks', semester: sem);

          final Set<String> allCodes = {
            ...enrollments.where((e) => e['user_id'] == user.id).map((e) => e['course_code'].toString()),
            ...marks.where((e) => e['user_id'] == user.id).map((e) => e['course_code'].toString()),
          };

          for (final codeRaw in allCodes) {
            final code = codeRaw.toUpperCase().trim();
            if (code.isNotEmpty && !seenCodes.contains(code)) {
              seenCodes.add(code);
              courseData.add({'code': code, 'name': 'Course', 'faculty': '', 'room': ''});
            }
          }
        }
        
        _enrolledCourses = courseData..sort((a, b) => a['code']!.compareTo(b['code']!));
        
        final allExceptions = await _exceptionRepo.fetchExceptions();
        _pendingActions = allExceptions.where((a) {
          final metadata = a['metadata'] as Map<String, dynamic>? ?? {};
          return a['type'] == 'cancel' && metadata['pendingMakeup'] == true;
        }).toList();

        final weeksRaw = await repo.getTwoWeekSchedule(semCode, track: track, daysBack: 7);
        
        _twoWeekSchedule = weeksRaw.map((dayData) {
           final dateRaw = dayData['date'];
           final DateTime date = dateRaw is String 
               ? (DateTime.tryParse(dateRaw) ?? DateTime.now()) 
               : (dateRaw as DateTime? ?? DateTime.now());
             final processed = DashboardLogic.processDashboardData(dayData);
           return {
              'date': date,
              'dateStr': dayData['dateStr'],
              'isHoliday': dayData['isHoliday'] ?? false,
              'holidayReason': dayData['holidayReason'] ?? '',
              'events': dayData['events'] ?? [],
              'classes': processed['schedule'] ?? [],
           };
        }).toList();
      }
    } catch (e) {
      if (kDebugMode) debugPrint("Error loading schedule: $e");
      if (mounted) {
        showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _showCancelDialog(ScheduleItem item, String dateStr) async {
    final choice = await askCancelClass(context, item, DateTime.tryParse(dateStr));
    if (choice == null || !mounted) return;
    if (choice == CancelChoice.makeup) {
      final length = CourseUtils.parseTimeToDouble(item.endTime) - CourseUtils.parseTimeToDouble(item.startTime);
      return _showAddClassModal(
        _semesterCode!,
        originalCancelCode: item.courseCode,
        originalCancelDateStr: dateStr,
        sessionType: item.sessionType,
        minutes: length > 0 ? (length * 60).round() : 90,
      );
    }
    try {
      await _exceptionRepo.addCancellation(dateStr, item.courseCode, pendingMakeup: true, sessionType: item.sessionType);
      await _invalidateDashboardCache();
      _loadData();
      if (mounted) showAppSnackBar(context, 'Cancelled. Set a makeup any time in Pending Events.');
    } catch (e) {
      if (mounted) showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
    }
  }

  Future<void> _showDeleteDialog(ScheduleItem item, String dateStr) async {
    final day = DateTime.tryParse(dateStr);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this class?'),
        content: Text('You added ${item.courseCode}${day == null ? '' : ' on ${DateFormat('EEEE d MMMM').format(day)}'}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: EwuText.label(context.ewuColors.error)),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await _exceptionRepo.removeException(item.id);
      await _invalidateDashboardCache();
      _loadData();
    } catch (e) {
      if (mounted) showAppSnackBar(context, AuthErrorUtils.getFriendlyMessage(e), kind: AppSnackKind.error);
    }
  }

  void _showAddClassModal(String semesterCode, {
    String? originalCancelCode,
    String? originalCancelDateStr,
    String? resolveExceptionId,
    String? sessionType,
    int minutes = 90,
  }) {
    showAppSheet<void>(
      context,
      builder: (ctx) => AddManualClassSheet(
        minutes: minutes,
        enrolledCourses: _enrolledCourses,
        originalCancelCode: originalCancelCode,
        originalCancelDateStr: originalCancelDateStr,
        resolveExceptionId: resolveExceptionId,
        sessionType: sessionType,
        exceptionRepo: _exceptionRepo,
        onSaved: () async {
          await _invalidateDashboardCache();
          _loadDataForSemester(semesterCode);
        },
      ),
    );
  }

  Widget _buildPendingActionsTab() {
    return PendingEventsTab(
      pendingActions: _pendingActions,
      onRevert: (action) async {
        await _exceptionRepo.removeException(action['id'].toString());
        await _invalidateDashboardCache();
        _loadDataForSemester(_semesterCode!);
      },
      onMakeup: (action) {
        final code = action['course_code']?.toString() ?? 'Unknown';
        _showAddClassModal(
          _semesterCode!,
          originalCancelCode: code,
          resolveExceptionId: action['id'].toString(),
          sessionType: ExceptionRepository.cancelledSessionType(Map<String, dynamic>.from(action)),
        );
      },
    );
  }
}

