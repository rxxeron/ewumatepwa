import 'package:ewumate/core/constants/onboarding_steps.dart';
import 'package:ewumate/core/models/notification.dart' as model;
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/repositories/notification_repository.dart';
import 'package:ewumate/core/widgets/onboarding_overlay.dart';
import 'package:ewumate/core/widgets/primitives/ewu_form.dart';
import 'package:ewumate/core/widgets/primitives/ewu_pill_button.dart';
import 'package:ewumate/features/auth/forgot_password_screen.dart';
import 'package:ewumate/features/auth/login_screen.dart';
import 'package:ewumate/features/auth/register_screen.dart';
import 'package:ewumate/features/notifications/presentation/notifications_screen.dart';
import 'package:ewumate/features/onboarding/presentation/welcome_tour_screen.dart';
import 'package:ewumate/features/profile/presentation/widgets/profile_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

model.Notification note(String id, String type, String title, String body, DateTime at, {bool read = false}) =>
    model.Notification(id: id, userId: 'u', type: type, title: title, body: body, createdAt: at, isRead: read);

void main() {
  setUpAll(loadBundledFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OnboardingOverlay.resetSession();
  });

  screens('signin', () => const LoginScreen());
  screens('register', () => const RegisterScreen());
  screens('forgot', () => const ForgotPasswordScreen());
  screens(
    'code',
    () => EwuFormPage(
      title: 'Reset password',
      bottom: [EwuPillButton(label: 'Save new password', height: 52, onPressed: () {})],
      children: [EwuCodeField(controller: TextEditingController(text: '481'))],
    ),
  );
  screens('tour1', () => WelcomeTourScreen(onDone: () {}));
  screens('tour2', () => WelcomeTourScreen(onDone: () {}), then: (t) async {
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(find.text('Always know what is next'), findsOneWidget);
  });
  screens('tip', () => const Scaffold(body: SizedBox.expand()), then: (t) async {
    OnboardingOverlay.show(
        context: t.element(find.byType(Scaffold)), featureKey: 'x', steps: OnboardingSteps.dashboard);
    await t.pumpAndSettle();
    expect(find.text('Tip 1 of 2'), findsOneWidget);
  });
  screens(
    'profile',
    () => Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const ProfileStatsGrid(profile: Profile(id: 'u', cgpa: 3.81, totalCreditsEarned: 78), coursesDone: 26),
          ProfileSection(title: 'Personal info', children: [
            ProfileInfoTile(label: 'Full name', value: 'Nusrat Jahan', onTap: () {}),
            ProfileInfoTile(label: 'Student ID', value: '2025-1-50-000', onTap: () {}),
            const ProfileInfoTile(label: 'First semester', value: 'Spring 2025'),
          ]),
          ProfileSection(title: 'Preferences', children: [
            ProfileActionTile(icon: Icons.notifications_active_outlined, title: 'Class reminders', onTap: () {}),
            ProfileActionTile(
                icon: Icons.dark_mode_outlined, title: 'Appearance', subtitle: 'Same as phone', onTap: () {}),
          ]),
          EwuPillButton(label: 'Sign out', height: 52, variant: EwuButtonVariant.danger, onPressed: () {}),
        ],
      ),
    ),
  );
  final now = DateTime.now();
  screens('notifications', () => const NotificationsScreen(), overrides: [
    userNotificationsProvider.overrideWith((_) => Stream.value([
          note('1', 'schedule', 'Digital Electronics in 60 min', 'Room 534', now),
          note('2', 'task', 'Lab report due tomorrow', 'ICE217, 11:59 PM', now, read: true),
          note('3', 'system', 'Advising opens Thursday', 'Set your picks before 9:00 AM',
              now.subtract(const Duration(days: 3)), read: true),
        ])),
  ]);
  screens('notifications_empty', () => const NotificationsScreen(),
      overrides: [userNotificationsProvider.overrideWith((_) => Stream.value(const []))]);

  testWidgets('create account points out what is missing', (tester) async {
    await pumpPhone(tester, const RegisterScreen());
    await tester.enterText(find.byType(TextFormField).at(2), '202521');
    await tester.enterText(find.byType(TextFormField).at(3), 'me@gmail.com');
    await tester.ensureVisible(find.widgetWithText(EwuPillButton, 'Create account'));
    await tester.tap(find.widgetWithText(EwuPillButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('The ID needs all 10 digits'), findsOneWidget);
    expect(find.text('Use your @std.ewubd.edu email'), findsOneWidget);
    expect(find.text('Required'), findsNWidgets(2));
  });

  testWidgets('the tour ends on its last page or with Skip', (tester) async {
    var done = 0;
    await pumpPhone(tester, WelcomeTourScreen(onDone: () => done++));
    for (var i = 1; i < OnboardingSteps.welcomeTour.length; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(done, 0);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(done, 1);
  });
}
