import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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

const _screenLocksCacheKey = 'ewumate_screen_locks_cache_v1';

final screenLocksProvider = StreamProvider<ScreenLocksConfig>((ref) async* {
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_screenLocksCacheKey);
    if (cached != null && cached.isNotEmpty) {
      final decoded = jsonDecode(cached);
      if (decoded is List) {
        yield ScreenLocksConfig.fromRows(
          decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        );
      }
    }
  } catch (_) {}

  // Download latest screen_locks on startup immediately
  try {
    final fresh = await Supabase.instance.client.from('screen_locks').select('*');
    final rows = List<Map<String, dynamic>>.from(fresh);
    await prefs?.setString(_screenLocksCacheKey, jsonEncode(rows));
    yield ScreenLocksConfig.fromRows(rows);
  } catch (_) {}

  // Keep synced in real time and persist updates to device
  await for (final rows in Supabase.instance.client
      .from('screen_locks')
      .stream(primaryKey: ['path'])) {
    try {
      await prefs?.setString(_screenLocksCacheKey, jsonEncode(rows));
    } catch (_) {}
    yield ScreenLocksConfig.fromRows(rows);
  }
});