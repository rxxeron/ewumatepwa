import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/data/data_providers.dart';
import 'core/data/db/app_database.dart';
import 'core/data/hive_import.dart';
import 'core/providers/session_guardian.dart';
import 'core/repositories/auth_repository.dart' hide authStateProvider;
import 'core/router/app_router.dart';
import 'core/services/app_update_service.dart';
import 'core/services/cache_service.dart';
import 'core/services/fcm_service.dart';
import 'core/services/reminder_coordinator.dart';
import 'core/services/saved_password_cleanup.dart';
import 'core/services/telemetry_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/ewu_theme_extension.dart';
import 'core/theme/theme_mode.dart';
import 'core/web/pwa_bridge.dart';
import 'core/web/pwa_controller.dart';
import 'features/auth/auth_providers.dart';
import 'firebase_options.dart';

String? globalFirebaseInitError;

Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    globalFirebaseInitError = e.toString();
    if (kDebugMode) debugPrint('[Boot] Firebase init error: $e');
  }
}

Future<void> _initSupabase() async {
  try {
    await SupabaseConfig.initialize();
  } catch (e) {
    if (kDebugMode) debugPrint('[Boot] Supabase init error: $e');
  }
}

void main() async {
  configureUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  // Sora and Inter are bundled (assets/fonts): nothing to download.
  GoogleFonts.config.allowRuntimeFetching = false;

  final cacheService = CacheService();
  final db = AppDatabase();
  AppDatabase.main = db;

  // Independent boot steps run in parallel (was: Hive -> Firebase -> Supabase, one after another).
  await Future.wait([
    cacheService.init().catchError((Object e) {
      if (kDebugMode) debugPrint('[Boot] Cache init error: $e');
    }),
    _initFirebase(),
    _initSupabase(),
    TelemetryService.init(),
    ThemeModeController.load(),
    removeSavedPortalPasswords(),
  ]);

  // FlutterFire requires the background handler to be registered before runApp.
  if (!kIsWeb && Firebase.apps.isNotEmpty) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  String? userId;
  try {
    userId = Supabase.instance.client.auth.currentUser?.id;
  } catch (_) {}
  await importLegacyHiveCache(db, userId: userId ?? cacheService.getLastUserId());

  runApp(
    ProviderScope(
      overrides: [
        cacheServiceProvider.overrideWithValue(cacheService),
        appDatabaseProvider.overrideWithValue(db),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(fcmServiceProvider).initialize().catchError((err) {
        if (kDebugMode) debugPrint('FCM Init Error: $err');
      });
      if (!kIsWeb) {
        AppUpdateService.checkForPlayStoreUpdate(db: ref.read(appDatabaseProvider));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.read(sessionGuardianProvider);
    // Keep the sync and reminder coordinators alive; rebuilt on sign-in / sign-out.
    ref.watch(syncCoordinatorProvider);
    ref.watch(reminderCoordinatorProvider);
    ref.watch(serviceWorkerUpdateListenerProvider);

    // Google sign-in comes back as a new page load: make sure the profile exists.
    ref.listen(authStateProvider, (_, next) {
      final user = next.value?.session?.user;
      if (user == null) return;
      ref.read(authRepositoryProvider).ensureProfileExists(user).catchError((Object e) {
        if (kDebugMode) debugPrint('Ensure profile error: $e');
      });
      ref.read(fcmServiceProvider).syncToken();
    });

    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'EWUmate',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ref.watch(themeModeProvider),
      themeAnimationDuration: Duration.zero,
      routerConfig: router,
      builder: (context, child) => _ThemedRoot(child: child!),
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Keeps [EwuColors.current] (the palette for code without a context) in step
/// with the theme, sets the status bar icons, and paints behind every page so
/// the fade between two pages never shows black.
class _ThemedRoot extends StatefulWidget {
  final Widget child;
  const _ThemedRoot({required this.child});

  @override
  State<_ThemedRoot> createState() => _ThemedRootState();
}

class _ThemedRootState extends State<_ThemedRoot> {
  bool? _wasDark;

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    EwuColors.current = colors;
    if (_wasDark != null && _wasDark != colors.isDark) {
      // Widgets that read AppColors do not listen to the theme: build them again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        void rebuild(Element e) {
          e.markNeedsBuild();
          e.visitChildren(rebuild);
        }
        (context as Element).visitChildren(rebuild);
      });
    }
    _wasDark = colors.isDark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (colors.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: colors.bg,
        systemNavigationBarIconBrightness: colors.isDark ? Brightness.light : Brightness.dark,
      ),
      child: ColoredBox(color: colors.bg, child: widget.child),
    );
  }
}
