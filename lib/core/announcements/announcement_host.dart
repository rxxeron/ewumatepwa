import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/data_providers.dart';
import '../data/sync/sync_status.dart';
import '../widgets/onboarding_overlay.dart';
import '../widgets/playstore_review_dialog.dart';
import 'announcement.dart';
import 'announcement_providers.dart';
import 'announcement_view.dart';
import '../services/tutorial_service.dart';

/// Shows the admin announcements on the dashboard: banners inline, and at most
/// one due popup per app session. When no popup is due once the first sync of
/// the session has finished (or after [settleAfter], offline), the Play Store
/// review prompt gets its turn, so two dialogs never stack.
class AnnouncementHost extends ConsumerStatefulWidget {
  /// Whether to try the Play Store review prompt when no popup is shown.
  final bool reviewPrompt;

  /// Clock, pause before the popup, and the longest wait for the first sync;
  /// replaceable in tests.
  @visibleForTesting
  final DateTime Function() now;
  @visibleForTesting
  final Duration popupDelay;
  @visibleForTesting
  final Duration settleAfter;

  const AnnouncementHost({
    super.key,
    this.reviewPrompt = true,
    this.now = DateTime.now,
    this.popupDelay = const Duration(milliseconds: 900),
    this.settleAfter = const Duration(seconds: 20),
  });

  /// A popup or the review prompt was shown in this app session.
  static bool _doneThisSession = false;

  @visibleForTesting
  static void resetSession() => _doneThisSession = false;

  @override
  ConsumerState<AnnouncementHost> createState() => _AnnouncementHostState();
}

class _AnnouncementHostState extends ConsumerState<AnnouncementHost> {
  /// Banners closed in this session.
  final _closed = <String>{};

  /// A check is running; another one must not start a second dialog.
  bool _checking = false;

  /// The config reflects this session's sync (or we stopped waiting for it).
  bool _settled = false;
  Timer? _settleTimer;

  @override
  void initState() {
    super.initState();
    _settleTimer = Timer(widget.settleAfter, _settle);
    // The first sync of the session ending means app_config is fresh.
    ref.listenManual<SyncStatus>(syncStatusProvider, (prev, next) {
      if ((prev?.syncing ?? false) && !next.syncing) _settle();
    });
  }

  void _settle() {
    if (_settled || !mounted) return;
    _settled = true;
    final all = ref.read(announcementsProvider).asData?.value;
    if (all != null) _check(all);
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    super.dispose();
  }

  /// Shows the first due popup; with none due and the config settled, tries
  /// the review prompt. Runs again on every config update until one of them
  /// has been shown, so a popup that arrives with the first sync still shows.
  Future<void> _check(List<Announcement> all) async {
    if (AnnouncementHost._doneThisSession || _checking || TutorialService.touredThisSession) return;
    _checking = true;
    try {
      final store = ref.read(announcementStoreProvider);
      final popup = await store.firstDuePopup(all, widget.now());
      if (!mounted || AnnouncementHost._doneThisSession) return;

      if (popup == null) {
        if (!_settled) return; // the next sync may still bring one
        await OnboardingOverlay.closed;
        if (!mounted || AnnouncementHost._doneThisSession) return;
        AnnouncementHost._doneThisSession = true;
        if (widget.reviewPrompt) await PlayStoreReviewDialog.checkAndShow(context);
        return;
      }

      await Future<void>.delayed(widget.popupDelay);
      await OnboardingOverlay.closed;
      if (!mounted || AnnouncementHost._doneThisSession) return;
      AnnouncementHost._doneThisSession = true;

      // Links open from the dashboard's context, after the dialog has closed.
      final hostContext = context;
      final closed = showDialog<void>(
        context: context,
        builder: (dialogContext) => AnnouncementView(
          announcement: popup,
          onClose: () => Navigator.of(dialogContext).pop(),
          onNeverAgain: () {
            store.dismiss(popup.id);
            Navigator.of(dialogContext).pop();
          },
          onOpen: (link) {
            if (hostContext.mounted) openAnnouncementLink(hostContext, link);
          },
        ),
      );
      // Counted only once the dialog is on screen.
      await store.recordShown(popup.id, widget.now());
      await closed;
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(announcementsProvider).asData?.value;
    if (all == null) return const SizedBox.shrink();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check(all);
    });

    final banners = all.where((a) => a.style == AnnouncementStyle.banner && !_closed.contains(a.id)).toList();
    if (banners.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final b in banners)
          AnnouncementView(
            key: ValueKey(b.id),
            announcement: b,
            onClose: () => setState(() => _closed.add(b.id)),
          ),
      ],
    );
  }
}
