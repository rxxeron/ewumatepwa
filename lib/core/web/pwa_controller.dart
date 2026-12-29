import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../router/app_router.dart' show rootNavigatorKey;
import 'pwa_bridge.dart';

/// Install and access state of the web build (the PWA).
@immutable
class PwaState {
  const PwaState({
    required this.isInstallable,
    required this.isStandalone,
    required this.isIOS,
    this.isBypassed = false,
  });

  /// The install prompt can be shown (Chromium browsers).
  final bool isInstallable;

  /// Running from the home screen.
  final bool isStandalone;
  final bool isIOS;

  /// Unlocked with ?rxxeron=true (kept in localStorage).
  final bool isBypassed;

  /// The web edition is for iOS / iPadOS; Android users are sent to the
  /// Play Store build. Native builds always have access.
  bool get hasAccess => !kIsWeb || isIOS || isBypassed;

  PwaState copyWith({bool? isInstallable, bool? isStandalone, bool? isIOS, bool? isBypassed}) => PwaState(
        isInstallable: isInstallable ?? this.isInstallable,
        isStandalone: isStandalone ?? this.isStandalone,
        isIOS: isIOS ?? this.isIOS,
        isBypassed: isBypassed ?? this.isBypassed,
      );
}

class PwaController extends Notifier<PwaState> {
  @override
  PwaState build() {
    if (!kIsWeb) {
      return const PwaState(isInstallable: false, isStandalone: false, isIOS: false, isBypassed: true);
    }
    pwaOnInstallable(() => state = state.copyWith(isInstallable: true));
    pwaOnInstalled(() => state = state.copyWith(isInstallable: false, isStandalone: true));
    var bypassed = pwaIsBypassed();
    if (!bypassed && Uri.base.queryParameters['rxxeron'] == 'true') {
      pwaSetBypassed();
      bypassed = true;
    }
    return PwaState(
      isInstallable: pwaIsInstallable(),
      isStandalone: pwaIsStandalone(),
      isIOS: pwaIsIOS(),
      isBypassed: bypassed,
    );
  }

  void setBypassed() {
    if (!kIsWeb || state.isBypassed) return;
    pwaSetBypassed();
    state = state.copyWith(isBypassed: true);
  }

  Future<bool> installApp() async {
    if (!kIsWeb) return false;
    final accepted = await pwaTriggerInstall();
    if (accepted) state = state.copyWith(isInstallable: false);
    return accepted;
  }
}

final pwaControllerProvider = NotifierProvider<PwaController, PwaState>(PwaController.new);

/// Web: when the service worker has a new version waiting, offer a reload.
/// Read once at start-up (kept alive); does nothing on Android/iOS.
final serviceWorkerUpdateListenerProvider = Provider<void>((ref) {
  if (!kIsWeb) return;

  void showUpdateSnackBar() {
    final context = rootNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('A new version of EWUmate is available.'),
          action: SnackBarAction(label: 'Update', onPressed: swApplyUpdate),
          duration: Duration(days: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  swOnUpdate(showUpdateSnackBar);
  if (swUpdatePending()) {
    WidgetsBinding.instance.addPostFrameCallback((_) => showUpdateSnackBar());
  }
});
