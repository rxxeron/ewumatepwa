import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/auth_providers.dart';
import '../data/data_providers.dart';
import '../providers/feature_flag_provider.dart';
import 'primitives/ewu_empty_state.dart';

/// Who the user is, for the bypass lists of admin screen locks.
final screenLockUserIdsProvider = Provider<List<String?>>((ref) => [
      ref.watch(currentUserIdProvider),
      Supabase.instance.client.auth.currentUser?.email,
      ref.watch(profileProvider).asData?.value?.studentId,
    ]);

/// The admin lock message of [path] for this user, or null when it is open.
final screenLockMessageProvider = Provider.family<String?, String>((ref, path) =>
    ref.watch(screenLocksProvider).asData?.value.lockedMessageFor(path,
        userIdentifiers: ref.watch(screenLockUserIdsProvider)));

/// Applies the admin screen lock of [lockPath] to a tab inside a hub screen.
///
/// The router locks whole routes; a hub (Academics, Advising) shows several
/// former screens as tabs of one route, so each tab checks the lock of the
/// path it used to have (e.g. /advising-sniper). The server keys are unchanged.
class ScreenLockGate extends ConsumerWidget {
  final String lockPath;
  final Widget child;
  const ScreenLockGate({super.key, required this.lockPath, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = ref.watch(screenLockMessageProvider(lockPath));
    if (message == null) return child;
    return EwuEmptyState(icon: Icons.lock_outline_rounded, title: 'Temporarily unavailable', subtitle: message);
  }
}
