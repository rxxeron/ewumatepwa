import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/core/utils/storage_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => StorageUrl.liveBaseOverride = 'https://live123.supabase.co');
  tearDown(() => StorageUrl.liveBaseOverride = null);

  group('StorageUrl (B4)', () {
    test('object path resolves on the live project', () {
      expect(StorageUrl.candidates('profile_images/u1/avatar.jpg?v=5'),
          ['https://live123.supabase.co/storage/v1/object/public/profile_images/u1/avatar.jpg?v=5']);
    });

    test('old-project storage URL: live copy first, original as fallback', () {
      const old = 'https://jwygjihrbwxhehijldiz.supabase.co/storage/v1/object/public/profile_images/u1/avatar.jpg?t=1';
      expect(StorageUrl.candidates(old), [
        'https://live123.supabase.co/storage/v1/object/public/profile_images/u1/avatar.jpg?t=1',
        old,
      ]);
    });

    test('live-project URLs and other hosts are used as is', () {
      const live = 'https://live123.supabase.co/storage/v1/object/public/promo/banner.png';
      const google = 'https://lh3.googleusercontent.com/a/abc=s96-c';
      expect(StorageUrl.candidates(live), [live]);
      expect(StorageUrl.candidates(google), [google]);
      expect(StorageUrl.candidates('https://x.supabase.co/rest/v1/thing'), ['https://x.supabase.co/rest/v1/thing']);
    });

    test('empty values give nothing', () {
      expect(StorageUrl.candidates(null), isEmpty);
      expect(StorageUrl.candidates('  '), isEmpty);
      expect(StorageUrl.candidates('nofolder'), isEmpty);
    });

    test('objectRef stores bucket/path with a version', () {
      expect(StorageUrl.objectRef('profile_images', 'u1/avatar.png', version: 7), 'profile_images/u1/avatar.png?v=7');
    });
  });

  group('daily activity day (E8)', () {
    test('uses the Asia/Dhaka calendar day', () {
      expect(ProfileRepository.dhakaDay(DateTime.utc(2026, 12, 7, 17, 59)), '2026-12-07');
      expect(ProfileRepository.dhakaDay(DateTime.utc(2026, 12, 7, 18, 0)), '2026-12-08');
    });
  });
}
