import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/data_providers.dart';
import '../data/repos/local_writer.dart';
import '../repositories/active_semester_repository.dart';
import '../../features/auth/auth_providers.dart';

part 'feature_flag_provider.g.dart';

/// Controls whether ads/banners are enabled for a given screen.
/// Currently disabled throughout the app.
final isAdEnabledForProvider = Provider.family<bool, String>((ref, screenName) {
  return false;
});

@riverpod
Future<bool> isAdvisingOpen(Ref ref) async {
  final profile = await ref.watch(profileProvider.future);
  if (profile == null) return false;

  final repo = ref.watch(activeSemesterRepositoryProvider);
  try {
    String track = profile.track ?? profile.semesterType;
    final res = await repo.getActiveSemester(track);
    return res['is_advising_open'] ?? false;
  } catch (_) {}
  return false;
}

@riverpod
Future<bool> isNextSemesterOpen(Ref ref) async {
  final profile = await ref.watch(profileProvider.future);
  if (profile == null) return false;

  final repo = ref.watch(activeSemesterRepositoryProvider);
  try {
    String track = profile.track ?? profile.semesterType;
    final res = await repo.getActiveSemester(track);
    return res['is_next_semester_open'] ?? false;
  } catch (_) {}
  return false;
}

/// Fetches the admin-controlled promo banner config from app_config.
/// Expected JSON shape:
/// {
///   "is_active": true,
///   "image_url": "https://...",
///   "link_url": "https://...",
///   "title": "Optional label"
/// }
/// app_config value by key from the local database (scope `reference`, pulled
/// when an admin changes it) — no network query per screen.
Future<Object?> _localConfig(Ref ref, String key) async {
  final rows = await ref.watch(localRowsProvider(('app_config', null)).future);
  final v = rows.where((r) => r['key'] == key).firstOrNull?['value'];
  if (v is String) {
    try {
      return jsonDecode(v);
    } catch (_) {}
  }
  return v;
}

final promoBannerProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final val = await _localConfig(ref, 'promo_banner');
  return val is Map ? Map<String, dynamic>.from(val) : null;
});

final isDonationPopupEnabledProvider = FutureProvider<bool>((ref) async {
  final val = await _localConfig(ref, 'donation_popup');
  return val is Map && val['is_active'] == true;
});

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
/// server that does not sync `screen_locks` yet) the table is read from the
/// server, and again on each resume. The last good read is kept on the device,
/// so a browser that opens offline before its first sync still enforces the
/// locks it saw last. After the first pull the local table is the only source,
/// so an empty table means "no locks" and an admin clearing every lock takes
/// effect.
const _screenLocksCacheKey = 'ewumate_screen_locks_cache_v1';

final screenLocksProvider = StreamProvider<ScreenLocksConfig>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final controller = StreamController<ScreenLocksConfig>();
  List<Map<String, dynamic>>? rows;
  bool? synced;
  // Last successful server read (or the copy saved from one); kept until a
  // newer read succeeds.
  ScreenLocksConfig? direct;
  // The saved copy has been loaded (or found missing).
  var cacheLoaded = false;
  // A fresh server read is wanted (first use, or after a resume).
  var stale = true;
  var fetching = false;
  // Bumped on resume so a server read started before it is redone.
  var generation = 0;

  Future<void> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_screenLocksCacheKey);
      if (cached != null && cached.isNotEmpty && direct == null) {
        final decoded = jsonDecode(cached);
        if (decoded is List) {
          direct = ScreenLocksConfig.fromRows(
            decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
          );
        }
      }
    } catch (_) {}
    cacheLoaded = true;
  }

  // Saves run one at a time, in order. A server read ([fromServer]) is dropped
  // once synced local rows are the source, so a read started before the first
  // sync cannot overwrite the newer synced copy.
  Future<void> saveChain = Future.value();
  Future<void> saveCache(List<Map<String, dynamic>> value, {bool fromServer = false}) {
    return saveChain = saveChain.then((_) async {
      if (fromServer && (synced == true || (rows?.isNotEmpty ?? false))) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_screenLocksCacheKey, jsonEncode(value));
      } catch (_) {}
    });
  }

  Future<void> emit() async {
    final r = rows;
    final s = synced;
    if (r == null || s == null || controller.isClosed) return;
    if (r.isNotEmpty || s) {
      controller.add(ScreenLocksConfig.fromRows(r));
      // Keep the saved copy current too, so an older build (which reads only
      // this key) still has the newest locks after a rollback.
      unawaited(saveCache(r));
      return;
    }
    if (!cacheLoaded) await loadCache();
    if (stale) {
      // Enforce the saved locks while the server read runs; a slow or stalled
      // request must not leave locked screens open.
      final saved = direct;
      if (saved != null && !fetching && !controller.isClosed && synced != true && (rows?.isEmpty ?? true)) {
        controller.add(saved);
      }
      // A read is already running: it emits when done, and re-reads if a
      // resume happened meanwhile.
      if (fetching) return;
      fetching = true;
      try {
        while (true) {
          final started = generation;
          List<Map<String, dynamic>>? result;
          try {
            final fresh = await Supabase.instance.client
                .from('screen_locks')
                .select('path, locked, message, bypass_users');
            result = List<Map<String, dynamic>>.from(fresh);
          } catch (_) {}
          if (controller.isClosed) return;
          if (result != null) {
            direct = ScreenLocksConfig.fromRows(result);
            await saveCache(result, fromServer: true);
          }
          // A resume while this read ran: read again so the post-resume state
          // wins. A failed re-read keeps the last good locks.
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
