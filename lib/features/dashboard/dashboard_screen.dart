import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drift/drift.dart' show StringExpressionOperators, BooleanExpressionOperators;
import '../../core/data/data_providers.dart';

import '../../core/models/task.dart';
import '../../core/providers/connectivity_provider.dart';
import '../../core/providers/scaffold_provider.dart';
import '../../core/services/fcm_service.dart';
import '../../core/theme/ewu_theme_extension.dart';
import '../../core/utils/time_utils.dart';
import '../../core/widgets/animations/fade_in_slide.dart';
import '../../core/widgets/animations/skeleton_loader.dart';
import '../../core/widgets/ewumate_app_bar.dart';
import '../../core/widgets/onboarding_overlay.dart';
import '../../core/constants/onboarding_steps.dart';
import '../auth/auth_providers.dart';
import '../tasks/presentation/widgets/add_task_bottom_sheet.dart';
import 'controllers/dashboard_controller.dart';
import 'dashboard_logic.dart';
import 'widgets/dashboard_banner_tray.dart';
import 'widgets/dashboard_exam_timeline.dart';
import 'widgets/dashboard_header.dart';
import 'widgets/dashboard_overdue_checkpoint.dart';
import 'widgets/dashboard_schedule_timeline.dart';
import 'widgets/dashboard_tasks_preview.dart';
import 'widgets/pending_attendance_widget.dart';
import 'widgets/attendance_sync_card.dart';
import '../../core/announcements/announcement_host.dart';
import '../../core/widgets/ewu_campus.dart';
import 'package:flutter/foundation.dart';

/// Clean, modularized DashboardScreen (<250 lines).
/// Delegates data mutations, caching, and background jobs to [DashboardController].
class DashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback? onSeeAllTasks;

  const DashboardScreen({super.key, this.onSeeAllTasks});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late final DashboardController _controller = DashboardController(
    onStateChanged: () {
      if (mounted) setState(() {});
    },
  );

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _controller.refreshDashboard(ref: ref).then((_) {
      _checkAndShowPendingNotifications();
    });
    _showDashboardTutorial();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A browser only asks after a tap: see the banner.
      if (mounted && !kIsWeb) {
        ref.read(fcmServiceProvider).promptNotificationPermission(context: context, showSettingsDialog: false);
      }
    });

    // Local recompute only (time moves on: "next class"); no network involved any more.
    _refreshTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted) _controller.refreshDashboard(ref: ref, isSilent: true);
    });

    // Coming back after a class (or from its attendance prompt): list it right away.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (mounted) _controller.refreshDashboard(ref: ref, isSilent: true);
    });

    // Re-derive immediately when the underlying local rows change (sync or an edit).
    final db = ref.read(appDatabaseProvider);
    _dataChanges = (db.select(db.syncedRows)
          ..where((t) =>
              t.tbl.isIn(const ['user_semester_states', 'schedule_exceptions', 'tasks', 'active_semester', 'enrollments']) |
              t.tbl.like('calendar\\_%', escapeChar: '\\')))
        .watch()
        .skip(1)
        .listen((_) {
      _changeDebounce?.cancel();
      _changeDebounce = Timer(const Duration(milliseconds: 400), () {
        if (mounted) _controller.refreshDashboard(ref: ref, isSilent: true);
      });
    });
  }

  AppLifecycleListener? _lifecycle;
  StreamSubscription<dynamic>? _dataChanges;
  Timer? _changeDebounce;

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _lifecycle?.dispose();
    _changeDebounce?.cancel();
    _dataChanges?.cancel();
    super.dispose();
  }

  void _checkAndShowPendingNotifications() {
    if (_controller.state.loadingInit) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final fcmService = ref.read(fcmServiceProvider);
        fcmService.isDashboardStable = true;

        final pending = fcmService.pendingAction;
        if (pending != null) {
          debugPrint("[FCM] Executing pending notification click inside stable Dashboard Screen");
          fcmService.showNotificationPopup(pending.title, pending.body, pending.url, pending.imageUrl);
          fcmService.clearPendingAction();
        }
      }
    });
  }

  void _showDashboardTutorial() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      OnboardingOverlay.show(
        context: context,
        featureKey: OnboardingSteps.dashboardKey,
        steps: OnboardingSteps.dashboard,
      );
    });
  }

  Future<void> _showTaskEditor(Map<String, dynamic> item) async {
    final saved = await showTaskSheet(context, task: Task.fromJson(item));
    if (saved == true && mounted) _controller.refreshDashboard(ref: ref);
  }

  Future<void> _markAttendanceForNextClass(ScheduleItem item) async {
    try {
      await _controller.markAttendanceForNextClass(ref: ref, item: item);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Attended ${item.courseCode} (${item.sessionType})!', style: GoogleFonts.sora()),
            backgroundColor: context.ewuColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not mark attendance: $e', style: GoogleFonts.sora()),
            backgroundColor: context.ewuColors.error,
          ),
        );
      }
    }
  }

  Future<void> _markSingleAttendance(Map<String, dynamic> item, String status) async {
    try {
      await _controller.markSingleAttendance(ref: ref, item: item, status: status);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${item['course_code']} (${item['session_type']}) marked as ${status == 'joined' ? 'attended' : 'missed'}!'),
            backgroundColor: status == 'joined' ? context.ewuColors.success : context.ewuColors.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save attendance: $e'),
            backgroundColor: context.ewuColors.error,
          ),
        );
      }
    }
  }

  Future<void> _markMultipleAttendance(List<Map<String, dynamic>> items, String status) async {
    try {
      final count = await _controller.markMultipleAttendance(ref: ref, items: items, status: status);
      if (mounted && count > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$count session(s) marked as ${status == 'joined' ? 'attended' : 'missed'}!'),
            backgroundColor: status == 'joined' ? context.ewuColors.success : context.ewuColors.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save: $e'),
            backgroundColor: context.ewuColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _controller.user;
    if (user == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Session expired. Please log in again.',
              style: GoogleFonts.inter(color: context.ewuColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.go('/login'),
              child: const Text('Log in'),
            ),
          ],
        ),
      );
    }

    final state = _controller.state;

    if (state.loadingInit) {
      return Container(
        color: Colors.transparent,
        child: Column(
          children: [
            const EWUmateAppBar(title: "EWUmate", showMenu: true),
            Expanded(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const [
                    SkeletonLoader(width: double.infinity, height: 100, margin: EdgeInsets.all(20), borderRadius: 24),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          SkeletonLoader(width: 150, height: 24),
                          SkeletonLoader(width: 100, height: 18),
                        ],
                      ),
                    ),
                    SkeletonLoader(width: double.infinity, height: 140, margin: EdgeInsets.all(20), borderRadius: 24),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: SkeletonLoader(width: 150, height: 24),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          SkeletonLoader(width: double.infinity, height: 80, margin: EdgeInsets.only(bottom: 12), borderRadius: 20),
                          SkeletonLoader(width: double.infinity, height: 80, margin: EdgeInsets.only(bottom: 12), borderRadius: 20),
                          SkeletonLoader(width: double.infinity, height: 80, margin: EdgeInsets.only(bottom: 12), borderRadius: 20),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final profileAsync = ref.watch(profileProvider);
    final profile = profileAsync.value;
    final greeting = TimeUtils.getGreeting();

    String displayName = _extractFriendlyName(profile?.nickname);
    if (displayName.isEmpty) {
      displayName = _extractFriendlyName(profile?.fullName);
    }
    if (displayName.isEmpty) {
      displayName = _extractFriendlyName(user.userMetadata?['full_name']?.toString());
    }
    if (displayName.isEmpty) {
      displayName = "Student";
    }

    final photoUrl = profile?.photoUrl ?? user.userMetadata?['avatar_url'] ?? user.userMetadata?['photoURL'];

    return Container(
      color: Colors.transparent,
      child: Column(
        children: [
          EWUmateAppBar(
            title: "EWUmate",
            showMenu: true,
            actions: [
              IconButton(
                icon: Icon(Icons.refresh_rounded, color: context.ewuColors.textPrimary),
                onPressed: () => _controller.refreshDashboard(ref: ref, isSilent: false, isManual: true),
              ),
            ],
          ),
          DashboardHeader(
            greeting: greeting,
            displayName: displayName,
            photoUrl: photoUrl?.toString(),
            email: user.email,
            onAvatarTap: () => ref.read(scaffoldKeyProvider).currentState?.openDrawer(),
          ),
          if (ref.watch(connectivityProvider).value == false)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: context.ewuColors.warning.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.wifi_off_rounded, color: context.ewuColors.warning, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "You're offline. Viewing saved schedule & data.",
                      style: GoogleFonts.inter(fontSize: 12, color: context.ewuColors.warning, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: EwuRefresh(
              onRefresh: () => _controller.refreshDashboard(ref: ref, isSilent: false, isManual: true),
              child: state.lastValidScheduleData == null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      children: [
                        SizedBox(height: 100),
                        Center(
                          child: Padding(
                            padding: EdgeInsets.all(20.0),
                            child: Text(
                              "Unable to connect to EWUmate.\nNo offline data found. Pull to refresh.",
                              textAlign: TextAlign.center,
                              style: TextStyle(color: context.ewuColors.textMuted, fontSize: 16),
                            ),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: Duration.zero,
                            child: DashboardBannerTray(
                              showUpdateBanner: state.showUpdateBanner,
                              updateUrl: state.isPlayStoreUser
                                  ? 'https://play.google.com/store/apps/details?id=com.rxxeron.ewumate'
                                  : (state.customApkUrl.isNotEmpty
                                      ? state.customApkUrl
                                      : 'https://play.google.com/store/apps/details?id=com.rxxeron.ewumate'),
                              onDismissUpdate: () => _controller.dismissUpdateBanner(),
                              showAdvisingBanner: state.showAdvisingBanner,
                              onAdvisingTap: () => context.push('/advising'),
                              semConfig: state.semConfig,
                            ),
                          ),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 20),
                            child: DashboardExamTimeline(
                              tasks: state.tasks,
                              onExamTap: (exam) => _showTaskEditor(exam),
                            ),
                          ),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 40),
                            child: DashboardOverdueCheckpoint(
                              tasks: state.tasks,
                              onComplete: (taskId) => _controller.markTaskCompleted(ref: ref, taskId: taskId),
                              onMiss: (taskId) => _controller.markTaskMissed(ref: ref, taskId: taskId),
                              onReschedule: (task) => _showTaskEditor(task),
                            ),
                          ),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 60),
                            child: const AnnouncementHost(),
                          ),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 80),
                            child: DashboardScheduleTimeline(
                              data: DashboardLogic.processDashboardData(state.lastValidScheduleData!),
                              onScheduleManagerTap: () => context.push('/schedule-manager'),
                              onMarkAttendance: (item) => _markAttendanceForNextClass(item),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 90),
                            child: AttendanceSyncCard(
                              onSynced: () => _controller.loadPendingAttendance(ref: ref),
                            ),
                          ),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 100),
                            child: PendingAttendanceWidget(
                              items: state.pendingAttendanceItems,
                              isSaving: state.isSavingAttendance,
                              onMarkSingle: (item, status) => _markSingleAttendance(item, status),
                              onMarkMultiple: (items, status) => _markMultipleAttendance(items, status),
                            ),
                          ),
                          FadeInSlide(
                            animate: !_controller.restored,
                            delay: const Duration(milliseconds: 120),
                            child: DashboardTasksPreview(
                              tasks: state.tasks,
                              onSeeAll: widget.onSeeAllTasks ?? () => context.push('/tasks'),
                              onTaskTap: (t) => _showTaskEditor(t),
                            ),
                          ),
                          const SizedBox(height: 80),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  static String _extractFriendlyName(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final parts = raw.trim().split(RegExp(r'\s+'));
    const honorifics = {'md', 'md.', 'mst', 'mst.', 'dr', 'dr.', 'mr', 'mr.', 'ms', 'ms.', 'sk', 'sk.', 'mohammad', 'mohammed', 'muhammad'};
    for (final p in parts) {
      if (!honorifics.contains(p.toLowerCase())) return p;
    }
    return parts.first;
  }
}
