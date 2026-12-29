import 'package:flutter/foundation.dart';

import '../config/supabase_config.dart';

/// Turns a stored image reference into URLs to load.
///
/// Stored values can be:
/// * an object path `<bucket>/<path>[?query]` (what the app stores now),
/// * a full Supabase Storage URL, possibly on an old project's host
///   (`https://<ref>.supabase.co/storage/v1/object/public/<bucket>/<path>`),
/// * any other URL (Google avatars, CDN banners), used as is.
///
/// A Storage URL on another `*.supabase.co` host is pointed at the same
/// bucket/path on the live project. Objects may not have been copied yet, so
/// [candidates] lists the live URL first and the original second; image
/// widgets try them in order.
class StorageUrl {
  StorageUrl._();

  static const _publicPrefix = '/storage/v1/object/public/';

  /// Live project base URL (no trailing slash); overridable in tests.
  @visibleForTesting
  static String? liveBaseOverride;

  static String get _liveBase {
    final base = liveBaseOverride ?? AppConfig.getSupabaseUrl;
    return base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  }

  /// URLs to try, best first (empty for a null/blank value).
  static List<String> candidates(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return const [];

    final uri = Uri.tryParse(v);
    if (uri == null || !uri.hasScheme) {
      // Object path "<bucket>/<path>".
      final path = v.startsWith('/') ? v.substring(1) : v;
      if (!path.contains('/') || _liveBase.isEmpty) return const [];
      return ['$_liveBase$_publicPrefix$path'];
    }

    final live = Uri.tryParse(_liveBase);
    final isSupabase = uri.host.endsWith('.supabase.co');
    final idx = uri.path.indexOf(_publicPrefix);
    if (!isSupabase || idx < 0 || live == null || live.host.isEmpty || uri.host == live.host) {
      return [v];
    }
    final rewritten = uri.replace(scheme: live.scheme, host: live.host, port: live.hasPort ? live.port : null).toString();
    return [rewritten, v];
  }

  /// Value to store for an uploaded object: `<bucket>/<path>`, plus a
  /// version query so caches pick up a replaced image.
  static String objectRef(String bucket, String path, {int? version}) =>
      '$bucket/$path${version == null ? '' : '?v=$version'}';
}
