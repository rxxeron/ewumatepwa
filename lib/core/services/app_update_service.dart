import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/data_providers.dart';
import '../data/db/app_database.dart';
import '../data/sync/sync_engine.dart';

class AppUpdateService {
  /// `min_build` of the local `app_config['update_info']` row (scope `reference`),
  /// or null when there is no minimum.
  static int? minBuildOf(Map<String, dynamic>? updateInfoRow) {
    Object? v = updateInfoRow?['value'];
    if (v is String) {
      try {
        v = jsonDecode(v);
      } catch (_) {}
    }
    final m = v is Map ? v['min_build'] : null;
    if (m is num) return m.toInt();
    if (m is String) return int.tryParse(m.trim());
    return null;
  }

  /// True when the server requires a newer build than [currentBuild].
  static bool isBelowMinBuild(String currentBuild, int? minBuild) {
    if (minBuild == null) return false;
    final current = int.tryParse(currentBuild.trim());
    return current != null && current < minBuild;
  }

  /// The minimum build: the last `sync_check` value (preferred), else the
  /// local `app_config['update_info']` row.
  static int? effectiveMinBuild({String? serverValue, Map<String, dynamic>? updateInfoRow}) {
    final server = int.tryParse(serverValue?.trim() ?? '');
    return server ?? minBuildOf(updateInfoRow);
  }

  static Future<bool> _belowMinBuild(AppDatabase db) async {
    try {
      final minBuild = effectiveMinBuild(
        serverValue: await db.getValue(serverMinBuildKey),
        updateInfoRow: await db.getRow('app_config', 'update_info'),
      );
      if (minBuild == null) return false;
      final info = await PackageInfo.fromPlatform();
      return isBelowMinBuild(info.buildNumber, minBuild);
    } catch (_) {
      return false;
    }
  }

  /// Only installed apps are gated (the web app updates itself on reload).
  static bool get _gated => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// Opens the store page (Android: Play's immediate in-app update first).
  static Future<void> openStore() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final info = await InAppUpdate.checkForUpdate();
        if (info.updateAvailability == UpdateAvailability.updateAvailable) {
          await InAppUpdate.performImmediateUpdate();
          return;
        }
      } catch (_) {}
    }
    final pkg = (await PackageInfo.fromPlatform()).packageName;
    final url = defaultTargetPlatform == TargetPlatform.android
        ? 'https://play.google.com/store/apps/details?id=$pkg'
        : 'https://apps.apple.com/search?term=EWUmate';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  /// Checks Google Play Store directly for updates.
  /// Uses Flexible update for normal updates (downloads in background without disruption).
  /// Uses Immediate update if high priority is specified in Google Play Developer Console.
  /// When this build is below the server's `min_build` ([db] given), the
  /// Immediate update is used; if it is declined or fails, the app stays on the
  /// blocking update screen ([updateRequiredProvider]).
  static Future<void> checkForPlayStoreUpdate({AppDatabase? db}) async {
    // In-app updates only function on Android devices installed via Play Store
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || kDebugMode) {
      return;
    }

    try {
      final forced = db != null && await _belowMinBuild(db);
      final updateInfo = await InAppUpdate.checkForUpdate();

      if (updateInfo.updateAvailability == UpdateAvailability.updateAvailable) {
        if (updateInfo.immediateUpdateAllowed || forced) {
          await InAppUpdate.performImmediateUpdate();
        } else if (updateInfo.flexibleUpdateAllowed) {
          await InAppUpdate.startFlexibleUpdate();
          await InAppUpdate.completeFlexibleUpdate();
        }
      }
    } catch (e) {
      debugPrint('[AppUpdateService] Play Store update check failed: $e');
    }
  }
}

/// True while this installed build is below the server's minimum. The router
/// then shows only the update screen, so a declined or failed update cannot
/// leave the old build running.
final updateRequiredProvider = StreamProvider<bool>((ref) async* {
  if (!AppUpdateService._gated) {
    yield false;
    return;
  }
  final db = ref.watch(appDatabaseProvider);
  final build = (await PackageInfo.fromPlatform()).buildNumber;
  final server = (db.select(db.keyValues)..where((t) => t.key.equals(serverMinBuildKey)))
      .watchSingleOrNull()
      .map((r) => r?.value);
  String? serverValue;
  Map<String, dynamic>? row;
  bool compute() => AppUpdateService.isBelowMinBuild(
        build,
        AppUpdateService.effectiveMinBuild(serverValue: serverValue, updateInfoRow: row),
      );
  final controller = StreamController<bool>();
  final subs = [
    server.listen((v) {
      serverValue = v;
      controller.add(compute());
    }),
    db.watchRow('app_config', 'update_info').listen((v) {
      row = v;
      controller.add(compute());
    }),
  ];
  ref.onDispose(() {
    for (final s in subs) {
      s.cancel();
    }
    controller.close();
  });
  yield* controller.stream.distinct();
});
