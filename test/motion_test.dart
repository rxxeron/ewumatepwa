import 'package:ewumate/core/theme/ewu_page_transitions.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/animations/ewu_staggered.dart';
import 'package:ewumate/core/widgets/animations/fade_in_slide.dart';
import 'package:ewumate/core/widgets/primitives/ewu_floating_nav_bar.dart';
import 'package:ewumate/features/dashboard/controllers/dashboard_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bundled_fonts.dart';

const _transitions = PageTransitionsTheme(builders: {TargetPlatform.android: EwuPageTransitionsBuilder()});

double _opacityOf(WidgetTester tester, Finder child) => tester
    .widgetList<FadeTransition>(find.ancestor(of: child, matching: find.byType(FadeTransition)))
    .fold(1.0, (o, f) => o * f.opacity.value);

void main() {
  setUpAll(loadBundledFonts);

  group('kept Home state', () {
    final noon = DateTime(2026, 12, 19, 12);
    final kept = (userId: 'a', day: noon, state: DashboardState()..loadingInit = false);

    test('is reused by the same user on the same day', () {
      expect(DashboardController.restorable(kept, 'a', noon.add(const Duration(hours: 3))), same(kept.state));
    });

    test('is not shown to another user, signed out, or on another day', () {
      expect(DashboardController.restorable(kept, 'b', noon), isNull);
      expect(DashboardController.restorable(kept, null, noon), isNull);
      expect(DashboardController.restorable(kept, 'a', noon.add(const Duration(days: 1))), isNull);
      expect(DashboardController.restorable(null, 'a', noon), isNull);
    });
  });

  group('page transition', () {
    Future<void> open(WidgetTester tester, {bool reduceMotion = false}) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: nav,
        theme: ThemeData(platform: TargetPlatform.android, pageTransitionsTheme: _transitions),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: const Text('first'),
      ));
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('second')));
      await tester.pump();
    }

    testWidgets('the old page is gone before half way, and the new one ends fully shown', (tester) async {
      await open(tester);
      await tester.pump(const Duration(milliseconds: 120));
      expect(_opacityOf(tester, find.text('first', skipOffstage: false)), lessThan(0.01));
      await tester.pumpAndSettle();
      expect(_opacityOf(tester, find.text('second')), 1);
      expect(find.text('first'), findsNothing);
    });

    testWidgets('reduced motion shows the new page at once', (tester) async {
      await open(tester, reduceMotion: true);
      expect(_opacityOf(tester, find.text('second')), 1);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('FadeInSlide with animate false is visible on the first frame', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: FadeInSlide(animate: false, delay: Duration(seconds: 1), child: Text('x')),
    ));
    expect(_opacityOf(tester, find.byType(Text)), 1);
  });

  testWidgets('EwuStaggeredColumn accepts more children later', (tester) async {
    Widget column(int n) => MaterialApp(
          home: EwuStaggeredColumn(children: [for (var i = 0; i < n; i++) Text('c$i')]),
        );
    await tester.pumpWidget(column(1));
    await tester.pumpWidget(column(3));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, find.text('c2')), 1);
  });

  testWidgets('the bottom bar draws without a blur and reports taps', (tester) async {
    int? tapped;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [EwuColors.dark]),
      home: Scaffold(
        bottomNavigationBar: EwuFloatingNavBar(
          currentIndex: 0,
          onItemSelected: (i) => tapped = i,
          items: const [
            EwuNavItem(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home'),
            EwuNavItem(icon: Icons.check, activeIcon: Icons.check_circle, label: 'Tasks'),
          ],
        ),
      ),
    ));
    expect(find.byType(BackdropFilter), findsNothing);
    // Only the open tab shows its name; the others keep it for screen readers.
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Tasks'), findsNothing);
    expect(find.bySemanticsLabel('Tasks'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check));
    expect(tapped, 1);
    await tester.pumpAndSettle();
  });
}
