import 'package:ewumate/core/widgets/ewu_campus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

void main() {
  setUpAll(loadBundledFonts);

  for (final (name, dark, size) in [
    ('light', false, const Size(390, 844)),
    ('dark', true, const Size(390, 844)),
    ('sideways', false, const Size(740, 360)),
  ]) {
    testWidgets('a tap opens the building large, another closes it, $name', (tester) async {
      await pumpPhone(tester, const Scaffold(body: Center(child: EwuCampus(width: 84, expandable: true))),
          dark: dark, size: size);
      await tester.tap(find.byType(EwuCampus));
      await tester.pumpAndSettle();
      expect(find.text('East West University'), findsOneWidget);
      expect(tester.widget<EwuCampus>(find.byType(EwuCampus).last).width, greaterThan(300));
      expect(tester.takeException(), isNull);
      await tester.runAsync(() => precacheImage(
          tester.widget<Image>(find.byType(Image).last).image, tester.element(find.byType(Image).last)));
      await tester.pump();
      await capture(tester, 'campus_$name');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('East West University'), findsNothing);
    });
  }

  testWidgets('the loading building does not react to a tap', (tester) async {
    await pumpPhone(tester, const Scaffold(body: EwuLoading()));
    await tester.tap(find.byType(EwuCampus), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('East West University'), findsNothing);
  });
}
