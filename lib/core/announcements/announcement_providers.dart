import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repos/local_writer.dart';
import 'announcement.dart';

/// Every active announcement, from the local copy of app_config.
final announcementsProvider = FutureProvider<List<Announcement>>((ref) async {
  final rows = await ref.watch(localRowsProvider(('app_config', null)).future);
  return announcementsFromConfig({
    for (final r in rows)
      if (AnnouncementKeys.all.contains(r['key'])) r['key'] as String: r['value'],
  });
});

/// Impressions and dismissals per announcement, on this device. The keys are
/// the ones the feature announcement popup used, so earlier dismissals hold.
class AnnouncementStore {
  const AnnouncementStore();

  static String _count(String id) => 'popup_impressions_$id';
  static String _last(String id) => 'popup_last_shown_$id';
  static String _dismissed(String id) => 'popup_dismissed_$id';

  Future<AnnouncementSeen> seen(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_last(id));
    return AnnouncementSeen(
      count: prefs.getInt(_count(id)) ?? 0,
      lastShown: last == null || last == 0 ? null : DateTime.fromMillisecondsSinceEpoch(last),
      dismissed: prefs.getBool(_dismissed(id)) ?? false,
    );
  }

  Future<void> recordShown(String id, DateTime now) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_count(id), (prefs.getInt(_count(id)) ?? 0) + 1);
    await prefs.setInt(_last(id), now.millisecondsSinceEpoch);
  }

  Future<void> dismiss(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissed(id), true);
  }

  /// The first popup in [all] that is due now, or null.
  Future<Announcement?> firstDuePopup(List<Announcement> all, DateTime now) async {
    for (final a in all.where((a) => a.style == AnnouncementStyle.popup)) {
      if (isAnnouncementDue(a, await seen(a.id), now)) return a;
    }
    return null;
  }
}

final announcementStoreProvider = Provider<AnnouncementStore>((ref) => const AnnouncementStore());
