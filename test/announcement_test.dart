import 'package:ewumate/core/announcements/announcement.dart';
import 'package:ewumate/core/announcements/announcement_host.dart';
import 'package:ewumate/core/announcements/announcement_providers.dart';
import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/sync/sync_status.dart';
import 'package:ewumate/core/widgets/onboarding_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';

class _QuietSync extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus();
}

/// The announcement list, changeable during a test (a sync bringing new config).
class _Config extends Notifier<List<Announcement>> {
  @override
  List<Announcement> build() => const [];
  void set(List<Announcement> list) => state = list;
}

final _config = NotifierProvider<_Config, List<Announcement>>(_Config.new);

void main() {
  group('one list from the existing config keys', () {
    test('each active key becomes an announcement; inactive ones are left out', () {
      final list = announcementsFromConfig({
        'feature_announcement_popup': {
          'is_active': true,
          'campaign_id': 'reviews_v2',
          'title': 'Faculty reviews are live',
          'description': 'Rate your teachers.',
          'cta1_text': 'Open',
          'cta1_route': '/services/faculty-directory',
          'max_impressions': '2',
          'gap_days': 3,
        },
        // Stored as JSON text in some rows.
        'donation_popup': '{"is_active": false}',
        'promo_banner': '{"enabled": true, "image_url": "promo/banner.png", "link": "https://ewu.edu"}',
      });

      expect(list.map((a) => a.id), ['reviews_v2', 'promo_banner']);
      final popup = list.first;
      expect(popup.style, AnnouncementStyle.popup);
      expect((popup.title, popup.link, popup.maxImpressions, popup.gapDays),
          ('Faculty reviews are live', '/services/faculty-directory', 2, 3));
      final banner = list.last;
      expect((banner.style, banner.imageUrl, banner.link),
          (AnnouncementStyle.banner, 'promo/banner.png', 'https://ewu.edu'));
    });

    test('the donation popup has its texts even when the config is only a switch', () {
      final a = announcementsFromConfig({'donation_popup': {'is_active': true}}).single;
      expect(a.id, 'donation_popup');
      expect(a.title, isNotNull);
      expect(a.buttonText, isNull); // no link configured: only "Got it"
      expect(a.maxImpressions, 1);
    });

    test('entries that cannot be shown are skipped', () {
      expect(
        announcementsFromConfig({
          'feature_announcement_popup': {'is_active': true}, // no title
          'promo_banner': {'is_active': true, 'image_url': ''}, // no image
          'unrelated_key': {'is_active': true, 'title': 'x'},
        }),
        isEmpty,
      );
    });
  });

  group('how often', () {
    const a = Announcement(id: 'x', style: AnnouncementStyle.popup, maxImpressions: 3, gapDays: 4);
    final now = DateTime(2026, 12, 9);

    test('due when never shown', () => expect(isAnnouncementDue(a, const AnnouncementSeen(), now), isTrue));
    test('not within the gap', () {
      final seen = AnnouncementSeen(count: 1, lastShown: now.subtract(const Duration(days: 2)));
      expect(isAnnouncementDue(a, seen, now), isFalse);
    });
    test('due again after the gap', () {
      final seen = AnnouncementSeen(count: 1, lastShown: now.subtract(const Duration(days: 4)));
      expect(isAnnouncementDue(a, seen, now), isTrue);
    });
    test('not after the last impression or a dismissal', () {
      expect(isAnnouncementDue(a, const AnnouncementSeen(count: 3), now), isFalse);
      expect(isAnnouncementDue(a, const AnnouncementSeen(dismissed: true), now), isFalse);
    });
  });

  group('AnnouncementHost', () {
    setUpAll(loadBundledFonts);
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AnnouncementHost.resetSession();
    });

    const popup = Announcement(
      id: 'camp1',
      style: AnnouncementStyle.popup,
      title: 'New: Advising hub',
      body: 'Everything for advising in one place.',
      maxImpressions: 2,
    );

    Future<void> pumpHost(WidgetTester tester, List<Announcement> list) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncStatusProvider.overrideWith(_QuietSync.new),
            announcementsProvider.overrideWith((ref) async => list),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(body: AnnouncementHost(reviewPrompt: false, popupDelay: Duration.zero)),
          ),
        ),
      );
      // SharedPreferences and the dialog route settle over a few frames.
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pumpAndSettle();
      }
    }

    testWidgets('shows a due popup once and counts the impression', (tester) async {
      await pumpHost(tester, [popup]);
      expect(find.text('New: Advising hub'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('popup_impressions_camp1'), 1);

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text('New: Advising hub'), findsNothing);
    });

    testWidgets("Don't show again remembers the dismissal", (tester) async {
      await pumpHost(tester, [popup]);
      await tester.tap(find.text("Don't show again"));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('popup_dismissed_camp1'), isTrue);
    });

    testWidgets('a popup that arrives after the first (stale) config still shows', (tester) async {
      final container = ProviderContainer(overrides: [
        syncStatusProvider.overrideWith(_QuietSync.new),
        announcementsProvider.overrideWith((ref) async => ref.watch(_config)),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(body: AnnouncementHost(reviewPrompt: false, popupDelay: Duration.zero)),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pumpAndSettle();
        }
      }

      await settle();
      expect(find.text('New: Advising hub'), findsNothing);

      container.read(_config.notifier).set([popup]);
      await settle();
      expect(find.text('New: Advising hub'), findsOneWidget);
    });

    testWidgets('waits for the first-visit tips to close, never on top of them', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncStatusProvider.overrideWith(_QuietSync.new),
            announcementsProvider.overrideWith((ref) async => [popup]),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: Builder(builder: (context) {
                OnboardingOverlay.show(
                  context: context,
                  featureKey: 'home',
                  steps: const [OnboardingStep(title: 'Tip', description: 'Text', icon: Icons.info)],
                );
                return const AnnouncementHost(reviewPrompt: false, popupDelay: Duration(milliseconds: 500));
              }),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pumpAndSettle(const Duration(milliseconds: 600));
        }
      }

      await settle();
      expect(find.text('Tip'), findsOneWidget);
      expect(find.text('New: Advising hub'), findsNothing);

      await tester.tap(find.text('Got it!'));
      await settle();
      expect(find.text('Tip'), findsNothing);
      expect(find.text('New: Advising hub'), findsOneWidget);
    });

    testWidgets('a popup already dismissed (old campaign keys) is not shown', (tester) async {
      SharedPreferences.setMockInitialValues({'popup_dismissed_camp1': true});
      await pumpHost(tester, [popup]);
      expect(find.text('New: Advising hub'), findsNothing);
    });
  });
}
