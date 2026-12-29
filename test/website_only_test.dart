// What the website does differently from the phone app.
import 'dart:convert';

import 'package:ewumate/core/router/app_router.dart';
import 'package:ewumate/core/services/saved_password_cleanup.dart';
import 'package:ewumate/core/theme/app_theme.dart';
import 'package:ewumate/core/web/pwa_controller.dart';
import 'package:ewumate/core/web/session_passwords.dart';
import 'package:ewumate/features/advising/advising_run.dart';
import 'package:ewumate/features/auth/ios_only_gate_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';

void main() {
  setUpAll(loadBundledFonts);

  test('old plain text passwords are removed and the plan stays', () async {
    SharedPreferences.setMockInitialValues({
      'portal_local_saved_password': 'secret',
      advisingPlanKey: jsonEncode({'student_id': 'id', 'password': 'secret', 'course_preferences': {'CSE101': []}}),
      'appearance': 'dark',
    });
    await removeSavedPortalPasswords();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {advisingPlanKey, 'appearance'});
    expect(jsonDecode(prefs.getString(advisingPlanKey)!), {'student_id': 'id', 'course_preferences': {'CSE101': []}});
  });

  test('an unreadable plan goes, and an empty browser is fine', () async {
    SharedPreferences.setMockInitialValues({advisingPlanKey: '{"password":"sec'});
    await removeSavedPortalPasswords();
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await removeSavedPortalPasswords();
  });

  test('the advising password lives in memory, per student, until sign-out', () async {
    SharedPreferences.setMockInitialValues({});
    await AdvisingPasswordStore.write('a', 'pw');
    expect(await AdvisingPasswordStore.read('a'), 'pw');
    expect(await AdvisingPasswordStore.read('b'), isNull);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    SessionPasswords.clear();
    expect(await AdvisingPasswordStore.read('a'), isNull);
  });

  test('the gate page is open without signing in and has no lock', () {
    expect(routeLockApplies(iosOnlyPath), isFalse);
    const other = PwaState(isInstallable: true, isStandalone: false, isIOS: false);
    expect(other.copyWith(isBypassed: true).isBypassed, isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets('the gate page fits an iPhone SE with large text, ${dark ? 'dark' : 'light'}', (t) async {
      t.view.physicalSize = const Size(640, 1136);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.35), disableAnimations: true),
          child: child!,
        ),
        home: const IosOnlyGateScreen(),
      ));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Get it on Google Play'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
