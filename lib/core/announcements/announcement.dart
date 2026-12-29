import 'dart:convert';

/// How an announcement is shown: inline on the dashboard, or as a dialog.
enum AnnouncementStyle { banner, popup }

/// One admin message: the feature announcement, the donation popup and the
/// promo banner are all read into this shape (see [announcementsFromConfig]).
class Announcement {
  /// Stable id; impressions and dismissals are remembered per id.
  final String id;
  final AnnouncementStyle style;
  final String? badge;
  final String? title;
  final String? body;

  /// A stored image reference (resolved with StorageUrl when shown).
  final String? imageUrl;
  final String? buttonText;

  /// An app path ("/services") or a web address.
  final String? link;
  final String? secondaryButtonText;
  final String? secondaryLink;

  /// Shown at most this many times on a device; 0 means no limit.
  final int maxImpressions;

  /// Days to wait between two showings.
  final int gapDays;

  const Announcement({
    required this.id,
    required this.style,
    this.badge,
    this.title,
    this.body,
    this.imageUrl,
    this.buttonText,
    this.link,
    this.secondaryButtonText,
    this.secondaryLink,
    this.maxImpressions = 0,
    this.gapDays = 0,
  });
}

/// The app_config keys read as announcements. The server keys are unchanged.
abstract final class AnnouncementKeys {
  static const featureAnnouncement = 'feature_announcement_popup';
  static const donationPopup = 'donation_popup';
  static const promoBanner = 'promo_banner';
  static const all = [featureAnnouncement, donationPopup, promoBanner];
}

/// app_config values (key -> value, JSON text or already decoded) as one list
/// of announcements, popups first in [AnnouncementKeys.all] order. Inactive or
/// empty entries are left out.
List<Announcement> announcementsFromConfig(Map<String, Object?> config) {
  final out = <Announcement>[];
  for (final key in AnnouncementKeys.all) {
    final value = _asMap(config[key]);
    if (value == null || !_isActive(value)) continue;
    final a = switch (key) {
      AnnouncementKeys.featureAnnouncement => _featureAnnouncement(value),
      AnnouncementKeys.donationPopup => _donation(value),
      _ => _promoBanner(value),
    };
    if (a != null) out.add(a);
  }
  return out;
}

Announcement? _featureAnnouncement(Map<String, dynamic> v) {
  final title = _text(v['title']);
  if (title == null) return null;
  return Announcement(
    // The impressions of a campaign are remembered under its id, as before.
    id: _text(v['campaign_id']) ?? AnnouncementKeys.featureAnnouncement,
    style: AnnouncementStyle.popup,
    badge: _text(v['badge_text']),
    title: title,
    body: _text(v['description']),
    imageUrl: _text(v['image_url']),
    buttonText: _text(v['cta1_text']),
    link: _text(v['cta1_route']),
    secondaryButtonText: _text(v['cta2_text']),
    secondaryLink: _text(v['cta2_route']),
    maxImpressions: _int(v['max_impressions'], 3),
    gapDays: _int(v['gap_days'], 4),
  );
}

Announcement _donation(Map<String, dynamic> v) {
  final link = _text(v['link_url']) ?? _text(v['link']);
  return Announcement(
    id: AnnouncementKeys.donationPopup,
    style: AnnouncementStyle.popup,
    title: _text(v['title']) ?? 'Enjoying EWUmate?',
    body: _text(v['description']) ??
        'EWUmate is built and run by students. If it helps you, consider supporting its development.',
    imageUrl: _text(v['image_url']),
    buttonText: _text(v['button_text']) ?? (link == null ? null : 'Support EWUmate'),
    link: link,
    maxImpressions: _int(v['max_impressions'], 1),
    gapDays: _int(v['gap_days'], 7),
  );
}

Announcement? _promoBanner(Map<String, dynamic> v) {
  final image = _text(v['image_url']);
  if (image == null) return null;
  return Announcement(
    id: AnnouncementKeys.promoBanner,
    style: AnnouncementStyle.banner,
    title: _text(v['title']),
    imageUrl: image,
    link: _text(v['link_url']) ?? _text(v['link']),
  );
}

/// What a device remembers about one announcement.
class AnnouncementSeen {
  final int count;
  final DateTime? lastShown;
  final bool dismissed;
  const AnnouncementSeen({this.count = 0, this.lastShown, this.dismissed = false});
}

/// May [a] be shown now, given what this device has [seen] of it?
bool isAnnouncementDue(Announcement a, AnnouncementSeen seen, DateTime now) {
  if (seen.dismissed) return false;
  if (a.maxImpressions > 0 && seen.count >= a.maxImpressions) return false;
  final last = seen.lastShown;
  if (last != null && a.gapDays > 0 && now.difference(last).inDays < a.gapDays) return false;
  return true;
}

Map<String, dynamic>? _asMap(Object? v) {
  if (v is String) {
    try {
      v = jsonDecode(v);
    } catch (_) {
      return null;
    }
  }
  return v is Map ? Map<String, dynamic>.from(v) : null;
}

bool _isActive(Map<String, dynamic> v) => v['is_active'] == true || v['enabled'] == true;

String? _text(Object? v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

int _int(Object? v, int fallback) => int.tryParse(v?.toString() ?? '') ?? fallback;
