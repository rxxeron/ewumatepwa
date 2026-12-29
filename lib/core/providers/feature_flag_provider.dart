import 'dart:async';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/data_providers.dart';

/// Admin announcements (promo banner, donation popup, feature announcement)
/// are read in core/announcements.

class ScreenLockRule {
  const ScreenLockRule({
    required this.locked,
    required this.message,
    this.bypassUsers = const [],
  });
  final bool locked;
  final String message;
  final List<String> bypassUsers;
}

class ScreenLocksConfig {
  const ScreenLocksConfig({
    this.screens = const {},
    this.globalBypassUsers = const [],
    this.defaultMessage = 'This feature is temporarily unavailable by admin.',
  });

  final Map<String, ScreenLockRule> screens;
  final List<String> globalBypassUsers;
  final String defaultMessage;

  static bool _isBypassed(List<String> allowlist, Iterable<String?> userIdentifiers) {
    if (allowlist.isEmpty) return false;
    final normalizedAllow = allowlist.map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty).toSet();
    for (final id in userIdentifiers) {
      final norm = (id ?? '').trim().toLowerCase();
      if (norm.isNotEmpty && normalizedAllow.contains(norm)) {
        return true;
      }
    }
    return false;
  }

  String? lockedMessageFor(
    String location, {
    Iterable<String?> userIdentifiers = const [],
  }) {
    if (location == '/dashboard') return null;
    if (_isBypassed(globalBypassUsers, userIdentifiers)) return null;

    final direct = screens[location];
    if (direct != null && direct.locked) {
      if (_isBypassed(direct.bypassUsers, userIdentifiers)) return null;
      return direct.message.trim().isNotEmpty ? direct.message.trim() : defaultMessage;
    }
    for (final entry in screens.entries) {
      if (entry.value.locked && location.startsWith('${entry.key}/')) {
        if (_isBypassed(entry.value.bypassUsers, userIdentifiers)) return null;
        return entry.value.message.trim().isNotEmpty ? entry.value.message.trim() : defaultMessage;
      }
    }
    return null;
  }

  static ScreenLocksConfig fromRows(List<Map<String, dynamic>> rows) {
    final parsed = <String, ScreenLockRule>{};
    var globalBypass = <String>[];
    for (final row in rows) {
      final path = (row['path'] ?? '').toString();
      if (path.isEmpty) continue;
      final bypass = (row['bypass_users'] is List)
          ? (row['bypass_users'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      if (path == '__global__') {
        globalBypass = bypass;
        continue;
      }
      parsed[path] = ScreenLockRule(
        locked: row['locked'] == true,
        message: (row['message'] ?? '').toString(),
        bypassUsers: bypass,
      );
    }
    return ScreenLocksConfig(screens: parsed, globalBypassUsers: globalBypass);
  }
}

/// Admin screen locks, from the local database (scope `locks`, pulled on app
/// open and resume like the other admin settings). No Realtime subscription:
/// a change reaches a device on its next sync instead of instantly.
///
/// Until the `locks` scope has completed its first pull (new install, or a
/// server that does not sync `screen_locks` yet) the table is read once from the
/// server. After that the local table is the only source, so an empty table
/// means "no locks" and an admin clearing every lock takes effect.
final screenLocksProvider = StreamProvider<ScreenLocksConfig>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final controller = StreamController<ScreenLocksConfig>();
  List<Map<String, dynamic>>? rows;
  bool? synced;
  // Last successful server read; kept until a newer read succeeds.
  ScreenLocksConfig? direct;
  // A fresh server read is wanted (first use, or after a resume).
  var stale = true;
  var fetching = false;
  // Bumped on resume so a server read started before it is discarded and redone.
  var generation = 0;

  Future<void> emit() async {
    final r = rows;
    final s = synced;
    if (r == null || s == null || controller.isClosed) return;
    if (r.isNotEmpty || s) {
      controller.add(ScreenLocksConfig.fromRows(r));
      return;
    }
    if (stale) {
      // A read is already running: it emits when done, and re-reads if a
      // resume happened meanwhile.
      if (fetching) return;
      fetching = true;
      try {
        while (true) {
          final started = generation;
          ScreenLocksConfig? result;
          try {
            final fresh = await Supabase.instance.client.from('screen_locks').select('path, locked, message, bypass_users');
            result = ScreenLocksConfig.fromRows(List<Map<String, dynamic>>.from(fresh));
          } catch (_) {}
          if (controller.isClosed) return;
          // A read that a resume overtook is still kept when it is the only
          // good one, so a failed re-read cannot leave the router without locks.
          if (result != null && (started == generation || direct == null)) direct = result;
          if (started != generation) continue;
          // A failed first read is retried on the next change; a failed
          // refresh keeps the previous locks until the next resume.
          stale = direct == null;
          break;
        }
      } finally {
        fetching = false;
      }
    }
    // Re-check: the first sync may have finished while the server read ran.
    if (controller.isClosed || synced == true || (rows?.isNotEmpty ?? false)) return;
    controller.add(direct ?? const ScreenLocksConfig());
  }

  final rowsSub = db.watchRows('screen_locks').listen((value) {
    rows = value;
    emit();
  }, onError: controller.addError);
  final scopeSub = (db.select(db.syncScopes)..where((t) => t.scope.equals('locks')))
      .watchSingleOrNull()
      .listen((state) {
    synced = state?.cursor != null;
    emit();
  }, onError: controller.addError);

  // Until the locks scope has synced, the server read is the only source, so
  // refresh it on every resume (the synced path updates through sync itself).
  final lifecycle = AppLifecycleListener(onResume: () {
    if (synced == true) return;
    generation++;
    stale = true;
    emit();
  });

  ref.onDispose(() {
    lifecycle.dispose();
    rowsSub.cancel();
    scopeSub.cancel();
    controller.close();
  });
  return controller.stream;
});
