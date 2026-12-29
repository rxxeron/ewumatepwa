import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/auth_providers.dart';

import '../data/data_providers.dart';
import '../providers/feature_flag_provider.dart';
import '../services/app_update_service.dart';
import '../web/pwa_controller.dart';
import '../../features/auth/ios_only_gate_screen.dart';
import '../../features/update/update_required_screen.dart';

import '../../features/auth/check_auth_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';

import '../../features/dashboard/dashboard_screen.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../../features/academics/academics_screen.dart';
import '../../features/services/presentation/services_screen.dart';
import '../../features/services/presentation/cover_page_screen.dart';
import '../../features/services/presentation/faculty_assignment_screen.dart';
import '../../features/faculty_directory/presentation/faculty_directory_screen.dart';
import '../../features/faculty_directory/presentation/faculty_details_screen.dart';
import '../../features/faculty_directory/presentation/faculty_list_screen.dart';
import '../../core/models/faculty.dart';
import '../../features/study_vault/presentation/study_vault_screen.dart';
import '../../features/study_vault/presentation/upload_study_material_screen.dart';
import '../../features/study_vault/presentation/my_study_materials_screen.dart';
import '../../core/widgets/main_shell.dart';

import '../../features/profile/presentation/profile_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/notifications/presentation/reminder_settings_screen.dart';
import '../../features/course_browser/presentation/course_browser_screen.dart';
import '../../features/advising/presentation/advising_hub_screen.dart';
import '../../features/schedule/presentation/schedule_screen.dart';
import '../../features/results/presentation/grade_entry_screen.dart';
import '../../features/tutorials/presentation/tutorials_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

const updateRequiredPath = '/update-required';

const iosOnlyPath = '/ios-only';

const _publicAuthRoutes = {
  iosOnlyPath,
  '/',
  '/login',
  '/login-callback',
  '/register',
  '/forgot-password',
};

/// New path -> the path admins lock it by (screen_locks keys are unchanged).
/// Tabs of a hub are gated in the hub itself (ScreenLockGate).
const _legacyLockPaths = {
  '/academics/grade-entry': '/results/grade-entry',
};

/// Hub screens show several former screens as tabs. Their route is not locked
/// as a whole: an old lock on '/advising' (the former planner) must not close
/// the hub. Each tab is gated by ScreenLockGate.
const hubRootPaths = {AcademicsRoutes.root, AdvisingHub.path};

/// Old paths of screens that are tabs of a hub now. Their locks are shown by
/// the tab's ScreenLockGate after the redirect, not by the router.
final hubTabRedirects = <GoRoute>[
  // The Academics area replaced these screens; old links open the matching tab.
  GoRoute(path: '/semester-progress', redirect: (context, state) => AcademicsRoutes.root),
  GoRoute(path: '/degree-progress', redirect: (context, state) => AcademicsRoutes.tab(AcademicsTab.degree)),
  GoRoute(path: '/semester-summary', redirect: (context, state) => AcademicsRoutes.tab(AcademicsTab.results)),
  // The Advising hub replaced these screens; old links open the matching tab.
  GoRoute(path: '/advising-sniper', redirect: (context, state) => advisingHubRedirect(state.uri, AdvisingHubTab.sniper)),
  GoRoute(path: '/portal-sync', redirect: (context, state) => advisingHubRedirect(state.uri, AdvisingHubTab.portal)),
];

/// The Advising hub with [tab] selected, keeping the query of the old link.
String advisingHubRedirect(Uri from, AdvisingHubTab tab) => Uri(
      path: AdvisingHub.path,
      queryParameters: {...from.queryParameters, 'tab': tab.name},
    ).toString();

/// Links to the Browse tab the Advising hub used to have open the Course Browser.
String? advisingBrowseRedirect(Uri from) {
  if (from.queryParameters['tab'] != 'browse') return null;
  final rest = {...from.queryParameters}..remove('tab');
  return Uri(path: '/courses', queryParameters: rest.isEmpty ? null : rest).toString();
}

/// Does the router itself apply the admin lock of [location]? Not for sign-in
/// pages, hub roots or old paths of hub tabs (the hub gates each tab).
/// Lock keys that a hub tab's ScreenLockGate shows. Other old paths that
/// redirect into a hub (such as /next-semester) keep their own router lock.
final hubTabLockPaths = {
  for (final t in AdvisingHubTab.values) t.lockPath,
  '/semester-progress',
  '/semester-summary',
  '/degree-progress',
};

bool routeLockApplies(String location) =>
    !_publicAuthRoutes.contains(location) &&
    !hubRootPaths.contains(location) &&
    !hubTabLockPaths.contains(location) &&
    // Onboarding steps are gated in the stepper by their old paths.
    !OnboardingStepId.values.any((s) => s.lockPath == location);

/// The onboarding screens are steps of one stepper now; old paths open the step.
final onboardingRedirects = <GoRoute>[
  GoRoute(path: 'profile-setup', redirect: (context, state) => OnboardingRoutes.step(OnboardingStepId.profile)),
  GoRoute(path: 'program', redirect: (context, state) => OnboardingRoutes.step(OnboardingStepId.program)),
  GoRoute(
    path: 'course-history',
    redirect: (context, state) {
      // Old callers passed these as `extra`.
      final extra = state.extra is Map ? state.extra as Map : const {};
      return OnboardingRoutes.step(
        OnboardingStepId.courses,
        admitted: extra['admittedSemester'] as String?,
        edit: extra['isEditMode'] == true,
      );
    },
  ),
  GoRoute(path: 'welcome-tour', redirect: (context, state) => OnboardingRoutes.tour),
];

class _AuthRefreshListenable extends ChangeNotifier {
  void notify() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _AuthRefreshListenable();
  ref.listen<String?>(currentUserIdProvider, (_, __) => refreshListenable.notify());
  ref.listen<AsyncValue<ScreenLocksConfig>>(screenLocksProvider, (_, __) => refreshListenable.notify());
  ref.listen(profileProvider, (_, __) => refreshListenable.notify());
  ref.listen(pwaControllerProvider, (_, __) => refreshListenable.notify());
  ref.listen<AsyncValue<bool>>(updateRequiredProvider, (_, __) => refreshListenable.notify());
  ref.read(screenLocksProvider);
  ref.onDispose(refreshListenable.dispose);

  String? lastLockNotice;

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    observers: [PosthogObserver()],
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      // The website is for iPhone and iPad.
      final access = ref.read(pwaControllerProvider).hasAccess;
      if (!access) return state.matchedLocation == iosOnlyPath ? null : iosOnlyPath;
      if (state.matchedLocation == iosOnlyPath) return '/';

      // A build below the server's minimum runs nothing but the update screen.
      final mustUpdate = ref.read(updateRequiredProvider).asData?.value ?? false;
      if (mustUpdate) return state.matchedLocation == updateRequiredPath ? null : updateRequiredPath;
      if (state.matchedLocation == updateRequiredPath) return '/';

      final uid = ref.read(currentUserIdProvider);
      if (uid == null && !_publicAuthRoutes.contains(state.matchedLocation)) {
        return '/login';
      }

      if (uid != null && routeLockApplies(state.matchedLocation)) {
        final locks = ref.read(screenLocksProvider).asData?.value;
        final userEmail = Supabase.instance.client.auth.currentUser?.email;
        final studentId = ref.read(profileProvider).asData?.value?.studentId;
        final ids = [uid, userEmail, studentId];
        // Pages that moved keep the lock key of their old path.
        final legacyPath = _legacyLockPaths[state.matchedLocation];
        final lockMsg = locks?.lockedMessageFor(state.matchedLocation, userIdentifiers: ids) ??
            (legacyPath == null ? null : locks?.lockedMessageFor(legacyPath, userIdentifiers: ids));
        if (lockMsg != null) {
          final noticeKey = '${state.matchedLocation}:$lockMsg';
          if (lastLockNotice != noticeKey) {
            lastLockNotice = noticeKey;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final ctx = rootNavigatorKey.currentContext;
              if (ctx != null && ctx.mounted) {
                ScaffoldMessenger.of(ctx)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(lockMsg),
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 5),
                    ),
                  );
              }
            });
          }
          return '/dashboard';
        }
        lastLockNotice = null;
      }

      return null;
    },
    routes: [
      GoRoute(name: 'UpdateRequired', path: updateRequiredPath, builder: (context, state) => const UpdateRequiredScreen()),
      GoRoute(name: 'IosOnlyGate', path: iosOnlyPath, builder: (context, state) => const IosOnlyGateScreen()),
      GoRoute(name: 'CheckAuth', path: '/', builder: (context, state) => const CheckAuthScreen()),
      GoRoute(name: 'LoginCallback', path: '/login-callback', builder: (context, state) => const CheckAuthScreen()),

      GoRoute(name: 'Login', path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(name: 'Register', path: '/register', builder: (context, state) => const RegisterScreen()),
      GoRoute(name: 'ForgotPassword', path: '/forgot-password', builder: (context, state) => const ForgotPasswordScreen()),

      GoRoute(
        name: 'Onboarding',
        path: OnboardingRoutes.root,
        builder: (context, state) {
          final q = state.uri.queryParameters;
          return OnboardingScreen(
            initialStep: OnboardingStepId.parse(q['step']),
            admittedSemester: q['admitted'],
            editCourses: q['edit'] == '1',
          );
        },
        routes: onboardingRedirects,
      ),

      // Main Pages wrapped in a single ShellRoute
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(name: 'Dashboard', path: '/dashboard', builder: (context, state) => const DashboardScreen()),
          GoRoute(name: 'Tasks', path: '/tasks', builder: (context, state) => const TasksScreen()),
          GoRoute(
            name: 'Academics',
            path: AcademicsRoutes.root,
            builder: (context, state) =>
                AcademicsScreen(initialTab: AcademicsTab.parse(state.uri.queryParameters['tab'])),
          ),
          GoRoute(name: 'Schedule', path: '/schedule-manager', builder: (context, state) => const ScheduleScreen()),
          GoRoute(name: 'Services', path: '/services', builder: (context, state) => const ServicesScreen()),
          GoRoute(name: 'CoverPage', path: '/services/cover-page', builder: (context, state) => const CoverPageScreen()),
          GoRoute(name: 'FacultyList', path: FacultyListScreen.path, builder: (context, state) => const FacultyListScreen()),
          GoRoute(
            name: 'FacultyDirectory',
            path: '/services/faculty-directory',
            builder: (context, state) => const FacultyDirectoryScreen(),
            routes: [
              GoRoute(
                name: 'FacultyDetails',
                path: 'details',
                builder: (context, state) {
                  final faculty = state.extra is Faculty ? state.extra as Faculty : null;
                  if (faculty == null) return const FacultyDirectoryScreen();
                  return FacultyDetailsScreen(faculty: faculty);
                },
              ),
            ],
          ),
          GoRoute(
            name: 'FacultyAssignment',
            path: '/services/faculty-assignment',
            builder: (context, state) {
              final extra = state.extra as Map<String, String>?;
              return FacultyAssignmentScreen(
                initialCourseCode: extra?['course_code'],
                initialSection: extra?['section'],
              );
            },
          ),
          GoRoute(
            name: 'StudyVault',
            path: '/services/study-vault',
            builder: (context, state) => const StudyVaultScreen(),
            routes: [
              GoRoute(
                name: 'UploadStudyMaterial',
                path: 'upload',
                builder: (context, state) => const UploadStudyMaterialScreen(),
              ),
              GoRoute(
                name: 'MyStudyMaterials',
                path: 'my-uploads',
                builder: (context, state) => const MyStudyMaterialsScreen(),
              ),
            ],
          ),
        ],
      ),

      // Drawer Pages
      GoRoute(
        name: 'Profile',
        path: '/profile',
        builder: (context, state) => ProfileScreen(openFeedback: state.uri.queryParameters['feedback']),
      ),
      GoRoute(name: 'Notifications', path: '/notifications', builder: (context, state) => const NotificationsScreen()),
      GoRoute(name: 'ReminderSettings', path: '/notifications/settings', builder: (context, state) => const ReminderSettingsScreen()),
      GoRoute(name: 'CourseBrowser', path: '/courses', builder: (context, state) => const CourseBrowserScreen()),
      GoRoute(
        path: '/next-semester',
        redirect: (context, state) => Uri(
          path: '/courses',
          queryParameters: state.uri.queryParameters.isEmpty ? null : state.uri.queryParameters,
        ).toString(),
      ),
      GoRoute(
        name: 'Advising',
        path: AdvisingHub.path,
        redirect: (context, state) => advisingBrowseRedirect(state.uri),
        builder: (context, state) =>
            AdvisingHubScreen(initialTab: AdvisingHubTab.parse(state.uri.queryParameters['tab'])),
      ),
      ...hubTabRedirects,
      GoRoute(name: 'GradeEntry', path: AcademicsRoutes.gradeEntry, builder: (context, state) => const GradeEntryScreen()),
      GoRoute(path: '/results/grade-entry', redirect: (context, state) => AcademicsRoutes.gradeEntry),
      // Feedback is a sheet on the profile now; old links open it there.
      GoRoute(path: '/feedback', redirect: (context, state) => '/profile?feedback=new'),
      GoRoute(name: 'Tutorials', path: '/tutorials', builder: (context, state) => const TutorialsScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

