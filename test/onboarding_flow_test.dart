import 'package:ewumate/core/providers/feature_flag_provider.dart';
import 'package:ewumate/core/router/app_router.dart';
import 'package:ewumate/core/widgets/screen_lock_gate.dart';
import 'package:ewumate/features/onboarding/presentation/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';

/// The stepper at '/onboarding' with stand-in steps: each shows its name and
/// the admitted semester, and a button that finishes it.
GoRouter _router(String location) => GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(path: '/dashboard', builder: (context, state) => const Text('dashboard')),
        GoRoute(
          path: OnboardingRoutes.root,
          builder: (context, state) {
            final q = state.uri.queryParameters;
            return OnboardingScreen(
              initialStep: OnboardingStepId.parse(q['step']),
              admittedSemester: q['admitted'],
              editCourses: q['edit'] == '1',
              stepBuilder: (step, flow) => Column(
                children: [
                  Text('step:${step.name} admitted:${flow.admittedSemester}'),
                  TextButton(
                    onPressed: () => flow.next(admittedSemester: step == OnboardingStepId.program ? 'SPRING2026' : null),
                    child: const Text('done'),
                  ),
                ],
              ),
            );
          },
          routes: onboardingRedirects,
        ),
      ],
    );

Future<GoRouter> _pump(WidgetTester tester, String location, {ScreenLocksConfig? locks}) async {
  final router = _router(location);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        screenLocksProvider.overrideWith((ref) => Stream.value(locks ?? const ScreenLocksConfig())),
        screenLockUserIdsProvider.overrideWithValue(const []),
      ],
      child: MaterialApp.router(theme: ThemeData.dark(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.text('done'));
  // The course history step reads SharedPreferences before moving on.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('step paths', () {
    expect(OnboardingRoutes.step(OnboardingStepId.program), '/onboarding?step=program');
    expect(OnboardingRoutes.editCourses, '/onboarding?step=courses&edit=1');
    expect(OnboardingRoutes.tour, '/onboarding?step=tour');
    expect(OnboardingStepId.parse('nope'), OnboardingStepId.profile);
  });

  testWidgets('steps run in order and end with the tour', (tester) async {
    final router = await _pump(tester, OnboardingRoutes.root);
    expect(find.text('1 of 3'), findsOneWidget);

    await _done(tester);
    expect(find.text('2 of 3'), findsOneWidget);

    await _done(tester);
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.text('step:courses admitted:SPRING2026'), findsOneWidget);

    await _done(tester);
    expect(find.textContaining('step:tour'), findsOneWidget);

    await _done(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
  });

  testWidgets('back goes one step, not out of the set-up', (tester) async {
    await _pump(tester, OnboardingRoutes.root);
    expect(find.byTooltip('Back'), findsNothing);
    await _done(tester);
    await _done(tester);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.textContaining('step:program'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('step:profile'), findsOneWidget);
  });

  testWidgets('a seen tour is skipped after the course history', (tester) async {
    SharedPreferences.setMockInitialValues({'tutorial_welcome_tour_v1': true});
    final router = await _pump(tester, OnboardingRoutes.step(OnboardingStepId.courses));
    await _done(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
  });

  testWidgets('a locked tour is skipped after the course history', (tester) async {
    final router = await _pump(
      tester,
      OnboardingRoutes.step(OnboardingStepId.courses),
      locks: const ScreenLocksConfig(
        screens: {'/onboarding/welcome-tour': ScreenLockRule(locked: true, message: 'Tour paused')},
      ),
    );
    await _done(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
  });

  testWidgets('the tour or the course history to edit open alone', (tester) async {
    await _pump(tester, OnboardingRoutes.tour);
    expect(find.text('step:tour admitted:null'), findsOneWidget);
    expect(find.text('Set up'), findsNothing);

    await _pump(tester, OnboardingRoutes.editCourses);
    expect(find.textContaining('step:courses'), findsOneWidget);
    expect(find.text('Set up'), findsNothing);
  });

  testWidgets('a step keeps the lock of its old path', (tester) async {
    await _pump(
      tester,
      OnboardingRoutes.step(OnboardingStepId.program),
      locks: const ScreenLocksConfig(
        screens: {'/onboarding/program': ScreenLockRule(locked: true, message: 'Program step paused')},
      ),
    );
    expect(find.text('Program step paused'), findsOneWidget);
    expect(find.textContaining('step:program'), findsNothing);
    expect(routeLockApplies('/onboarding/program'), isFalse);
  });

  group('old paths open their step', () {
    for (final (from, step) in [
      ('/onboarding/profile-setup', OnboardingStepId.profile),
      ('/onboarding/program', OnboardingStepId.program),
      ('/onboarding/course-history', OnboardingStepId.courses),
      ('/onboarding/welcome-tour', OnboardingStepId.tour),
    ]) {
      testWidgets(from, (tester) async {
        final router = await _pump(tester, from);
        expect(router.routerDelegate.currentConfiguration.uri.queryParameters['step'], step.name);
        expect(find.textContaining('step:${step.name}'), findsOneWidget);
      });
    }

    testWidgets('course history keeps the old extra as query', (tester) async {
      final router = await _pump(tester, '/dashboard');
      router.go('/onboarding/course-history', extra: {'isEditMode': true, 'admittedSemester': 'FALL2024'});
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.queryParameters, {
        'step': 'courses',
        'admitted': 'FALL2024',
        'edit': '1',
      });
    });
  });
}
