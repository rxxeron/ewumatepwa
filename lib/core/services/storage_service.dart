import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/storage_url.dart';

/// Uploads to Supabase Storage. Returns object references
/// (`<bucket>/<path>?v=<time>`), never full URLs, so a stored value keeps
/// working when the project (and so its URL) changes. Display them through
/// StorageUrl / StorageImage.
class StorageService {
  final SupabaseClient? _client;
  StorageService([this._client]);

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  static const profileBucket = 'profile_images';

  /// Replaces the user's avatar (`profile_images/<uid>/avatar.<ext>`).
  Future<String?> uploadProfileImage(XFile file, String uid) async {
    try {
      final name = file.name.isNotEmpty ? file.name : file.path;
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
      final path = '$uid/avatar.$ext';
      await _supabase.storage.from(profileBucket).uploadBinary(
            path,
            await file.readAsBytes(),
            fileOptions: const FileOptions(cacheControl: '0', upsert: true),
          );
      return StorageUrl.objectRef(profileBucket, path, version: DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      if (kDebugMode) debugPrint('Error uploading image: $e');
      return null;
    }
  }
}
