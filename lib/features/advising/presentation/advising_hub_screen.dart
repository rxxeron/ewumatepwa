import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/screen_lock_gate.dart';
import '../../services/presentation/portal_sync_screen.dart';
import '../advising_routes.dart';
import 'advising_sniper_screen.dart';

export '../advising_routes.dart';

/// Advising or Portal Sync, whichever the link names. Each keeps the admin lock
/// of the path it used to have.
class AdvisingHubScreen extends ConsumerWidget {
  final AdvisingHubTab initialTab;

  /// Builds the page; tests replace the real screens.
  @visibleForTesting
  final Widget Function(AdvisingHubTab tab)? tabBuilder;

  const AdvisingHubScreen({super.key, this.initialTab = AdvisingHubTab.sniper, this.tabBuilder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(screenLockMessageProvider(initialTab.lockPath));
    if (lock != null) {
      return FullGradientScaffold(
        appBar: EWUmateAppBar(title: initialTab.label, showBack: true),
        body: EwuEmptyState(icon: Icons.lock_outline_rounded, title: 'Temporarily unavailable', subtitle: lock),
      );
    }
    return tabBuilder?.call(initialTab) ??
        switch (initialTab) {
          AdvisingHubTab.sniper => const AdvisingSniperScreen(),
          AdvisingHubTab.portal => const PortalSyncScreen(),
        };
  }
}
