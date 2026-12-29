import 'package:ewumate/core/utils/refresh_utils.dart';
import 'package:ewumate/core/widgets/onboarding_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';

void main() {
  setUp(OnboardingOverlay.resetSession);

  setUpAll(loadBundledFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a quick double tap on "Got it!" closes the tips only, not the screen under them', (tester) async {
    var completed = 0;
    await tester.pumpWidget(const MaterialApp(home: Text('home')));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(
      builder: (context) => TextButton(
        onPressed: () => OnboardingOverlay.show(
          context: context,
          featureKey: 'double_tap',
          steps: const [OnboardingStep(title: 'Tip', description: 'Text', icon: Icons.info)],
          onComplete: () => completed++,
        ),
        child: const Text('screen'),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('screen'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Got it!'));
    await tester.tap(find.text('Got it!'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Got it!'), findsNothing);
    expect(find.text('screen'), findsOneWidget);
    expect(completed, 1);
  });

  testWidgets('a screen that asks for its tips on every redraw gets one copy', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        for (var i = 0; i < 3; i++) {
          OnboardingOverlay.show(
            context: context,
            featureKey: 'redraw',
            steps: const [OnboardingStep(title: 'Tip', description: 'Text', icon: Icons.info)],
          );
        }
        return const Text('screen');
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tip'), findsOneWidget);
    await tester.tap(find.text('Got it!'));
    await tester.pumpAndSettle();
    expect(find.text('Tip'), findsNothing);
  });

  testWidgets('refreshing for a screen that has closed does nothing', (tester) async {
    late WidgetRef kept;
    await tester.pumpWidget(ProviderScope(
      child: Consumer(builder: (_, ref, __) {
        kept = ref;
        return const SizedBox();
      }),
    ));
    await tester.pumpWidget(const SizedBox());
    expect(() => RefreshUtils.refreshAcademicData(kept), returnsNormally);
  });

  testWidgets('only one set of tips is shown per visit', (tester) async {
    SharedPreferences.setMockInitialValues({});
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) { ctx = c; return const SizedBox(); })));
    for (final key in ['first', 'second']) {
      OnboardingOverlay.show(context: ctx, featureKey: key, steps: [
        OnboardingStep(title: 'Tip $key', description: 'Text', icon: Icons.info),
      ]);
      await tester.pumpAndSettle();
    }
    expect(find.text('Tip first'), findsOneWidget);
    expect(find.text('Tip second'), findsNothing);
  });
}
