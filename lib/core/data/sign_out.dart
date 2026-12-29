import 'package:flutter/material.dart';
import '../theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/auth_repository.dart';
import 'data_providers.dart';
import '../theme/app_colors.dart';

/// Signs out without silently losing offline edits: tries to send queued
/// changes first and asks before discarding any that could not be sent.
/// Returns true when the user was signed out.
Future<bool> signOutSafely(BuildContext context, WidgetRef ref) async {
  final outbox = ref.read(outboxProvider);
  var pending = await outbox.pendingCount();

  if (pending > 0) {
    final coordinator = ref.read(syncCoordinatorProvider);
    if (coordinator != null) {
      try {
        await coordinator.syncNow().timeout(const Duration(seconds: 15));
      } catch (_) {}
      pending = await outbox.pendingCount();
    }
  }

  if (pending > 0) {
    if (!context.mounted) return false;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: Text('Unsynced changes', style: TextStyle(color: context.ewuColors.textPrimary)),
        content: Text(
          '$pending change${pending == 1 ? '' : 's'} made offline ha${pending == 1 ? 's' : 've'} not reached the '
          'server yet. Signing out now will lose ${pending == 1 ? 'it' : 'them'}.\n\n'
          'Connect to the internet and wait a moment to keep ${pending == 1 ? 'it' : 'them'}.',
          style: TextStyle(color: context.ewuColors.textSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay signed in')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Sign out anyway', style: TextStyle(color: context.ewuColors.error)),
          ),
        ],
      ),
    );
    if (discard != true) return false;
  }

  await ref.read(authRepositoryProvider).signOut();
  return true;
}
