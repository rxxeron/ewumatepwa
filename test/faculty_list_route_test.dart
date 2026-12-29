import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/sync/sync_status.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/providers/feature_flag_provider.dart';
import 'package:ewumate/core/router/app_router.dart';
import 'package:ewumate/core/services/app_update_service.dart';
import 'package:ewumate/features/auth/auth_providers.dart';
import 'package:ewumate/features/faculty_directory/presentation/faculty_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bundled_fonts.dart';

class _QuietSync extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus();
}

class _NoUser extends CurrentUserId {
  @override
  String? build() => null;
}

void main() {
  setUpAll(loadBundledFonts);

  test('/services/faculty-list is its own screen with its own lock', () {
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWith(_NoUser.new),
      screenLocksProvider.overrideWith((ref) => Stream.value(const ScreenLocksConfig())),
      profileProvider.overrideWith((ref) => Stream.value(null)),
      updateRequiredProvider.overrideWith((ref) => Stream.value(false)),
    ]);
    addTearDown(container.dispose);

    final router = container.read(appRouterProvider);
    final match = router.configuration.findMatch(Uri.parse(FacultyListScreen.path));
    final route = match.last.route;
    expect(route.path, FacultyListScreen.path);
    expect(route.name, 'FacultyList');
    expect(route.builder, isNotNull, reason: 'a screen, not a redirect');
    expect(route.redirect, isNull);

    // Screen locks key on the route itself again.
    expect(routeLockApplies(FacultyListScreen.path), isTrue);
  });

  testWidgets('lists the latest faculty list and archived snapshots', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        // The app bar's sync chip would otherwise open the real database.
        syncStatusProvider.overrideWith(_QuietSync.new),
        facultySnapshotsProvider.overrideWith((ref) async => [
              {'semester': 'Fall2026', 'timestamp': '2026-12-08T10:00:00Z', 'url': 'https://example.com/a.pdf'},
              {'semester': 'Fall2026', 'timestamp': '2026-12-07T10:00:00Z', 'url': 'https://example.com/b.pdf'},
            ]),
      ],
      child: MaterialApp(theme: ThemeData.dark(), home: const FacultyListScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Faculty List'), findsOneWidget);
    expect(find.text('Fall 2026 schedule'), findsOneWidget);
    expect(find.text('Open the latest'), findsOneWidget);
    expect(find.text('7 December'), findsOneWidget);
    expect(find.text('8 December'), findsNothing, reason: 'the latest one is not repeated below');
  });
}
