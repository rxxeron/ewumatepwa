import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/sync/sync_status.dart';
import 'package:ewumate/core/providers/feature_flag_provider.dart';
import 'package:ewumate/core/router/app_router.dart';
import 'package:ewumate/core/widgets/screen_lock_gate.dart';
import 'package:ewumate/features/academics/academics_screen.dart';
import 'package:ewumate/features/advising/presentation/advising_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/bundled_fonts.dart';

class _QuietSync extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus();
}

ScreenLocksConfig _lock(String path) =>
    ScreenLocksConfig(screens: {path: const ScreenLockRule(locked: true, message: 'Paused by admin')});

/// The hub at '/advising' with stand-in tab contents, under [locks].
Future<GoRouter> _pumpHub(WidgetTester tester, {String location = '/advising', ScreenLocksConfig? locks}) async {
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: AdvisingHub.path,
        builder: (context, state) => AdvisingHubScreen(
          initialTab: AdvisingHubTab.parse(state.uri.queryParameters['tab']),
          tabBuilder: (t) => Text('content:${t.name}'),
        ),
      ),
      ...hubTabRedirects,
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        syncStatusProvider.overrideWith(_QuietSync.new),
        screenLocksProvider.overrideWith((ref) => Stream.value(locks ?? const ScreenLocksConfig())),
        screenLockUserIdsProvider.overrideWithValue(const []),
      ],
      child: MaterialApp.router(theme: ThemeData.dark(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  setUpAll(loadBundledFonts);

  group('hub tab from the route', () {
    test('tab query names the tab; anything else opens the Sniper', () {
      expect(AdvisingHubTab.parse('sniper'), AdvisingHubTab.sniper);
      expect(AdvisingHubTab.parse('portal'), AdvisingHubTab.portal);
      expect(AdvisingHubTab.parse(null), AdvisingHubTab.sniper);
      // Old links to the removed planner or detached course browser.
      expect(AdvisingHubTab.parse('plan'), AdvisingHubTab.sniper);
      expect(AdvisingHubTab.parse('browse'), AdvisingHubTab.sniper);
      expect(AdvisingHub.tab(AdvisingHubTab.portal), '/advising?tab=portal');
    });

    test('links to the old Browse tab open the Course Browser', () {
      expect(advisingBrowseRedirect(Uri.parse('/advising?tab=browse')), '/courses');
      expect(advisingBrowseRedirect(Uri.parse('/advising?course=CSE101&tab=browse')), '/courses?course=CSE101');
      expect(advisingBrowseRedirect(Uri.parse('/advising?tab=portal')), isNull);
      expect(advisingBrowseRedirect(Uri.parse('/advising')), isNull);
    });

    testWidgets('/advising?tab=sniper opens the Sniper tab', (tester) async {
      await _pumpHub(tester, location: AdvisingHub.tab(AdvisingHubTab.sniper));
      expect(find.text('content:sniper'), findsOneWidget);
    });

    testWidgets('/advising alone opens the Sniper', (tester) async {
      await _pumpHub(tester);
      expect(find.text('content:sniper'), findsOneWidget);
      expect(find.text('My plan'), findsNothing);
    });
  });

  group('old paths redirect to their tab', () {
    test('query of the old link is kept', () {
      expect(
        advisingHubRedirect(Uri.parse('/advising-sniper?from=drawer'), AdvisingHubTab.sniper),
        '/advising?from=drawer&tab=sniper',
      );
      expect(advisingHubRedirect(Uri.parse('/portal-sync?tab=x'), AdvisingHubTab.portal), '/advising?tab=portal');
    });

    for (final (from, tab) in [
      ('/advising-sniper', AdvisingHubTab.sniper),
      ('/portal-sync', AdvisingHubTab.portal),
    ]) {
      testWidgets('$from opens ${tab.name}', (tester) async {
        final router = await _pumpHub(tester, location: '$from?from=drawer');
        expect(router.routerDelegate.currentConfiguration.uri.path, AdvisingHub.path);
        expect(router.routerDelegate.currentConfiguration.uri.queryParameters, {'from': 'drawer', 'tab': tab.name});
        expect(find.text('content:${tab.name}'), findsOneWidget);
      });
    }

    test('Academics old paths are hub redirects too', () {
      final paths = hubTabRedirects.map((r) => r.path);
      expect(paths, containsAll(['/semester-progress', '/degree-progress', '/semester-summary']));
      expect(AcademicsRoutes.tab(AcademicsTab.degree), '/academics?tab=degree');
    });
  });

  group('locks', () {
    test('the router does not lock hub roots or old tab paths as a whole', () {
      for (final p in ['/advising', '/academics', '/advising-sniper', '/portal-sync', '/semester-summary']) {
        expect(routeLockApplies(p), isFalse, reason: p);
      }
      // Course Browser is standalone again and keeps its own router lock.
      expect(routeLockApplies('/courses'), isTrue);
      expect(routeLockApplies('/next-semester'), isTrue);
      expect(routeLockApplies('/tasks'), isTrue);
      expect(routeLockApplies('/academics/grade-entry'), isTrue);
      expect(routeLockApplies('/login'), isFalse);
    });

    testWidgets('a locked page shows the lock; the other one still opens', (tester) async {
      final router = await _pumpHub(tester, location: AdvisingHub.tab(AdvisingHubTab.sniper), locks: _lock('/advising-sniper'));
      expect(find.text('Paused by admin'), findsOneWidget);
      expect(find.text('content:sniper'), findsNothing);

      router.go(AdvisingHub.tab(AdvisingHubTab.portal));
      await tester.pumpAndSettle();
      expect(find.text('content:portal'), findsOneWidget);
      expect(find.text('Paused by admin'), findsNothing);
    });

    testWidgets('an old lock on /advising does not close the page', (tester) async {
      await _pumpHub(tester, locks: _lock('/advising'));
      expect(find.text('Paused by admin'), findsNothing);
      expect(find.text('content:sniper'), findsOneWidget);
    });

    testWidgets('a bypass user sees the locked tab', (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const ScreenLockGate(lockPath: '/portal-sync', child: Text('open')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            screenLocksProvider.overrideWith(
              (ref) => Stream.value(
                const ScreenLocksConfig(
                  screens: {'/portal-sync': ScreenLockRule(locked: true, message: 'x', bypassUsers: ['me@ewu.edu'])},
                ),
              ),
            ),
            screenLockUserIdsProvider.overrideWithValue(const ['me@ewu.edu']),
          ],
          child: MaterialApp.router(theme: ThemeData.dark(), routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });
  });
}
