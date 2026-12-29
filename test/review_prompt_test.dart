import 'package:ewumate/core/widgets/playstore_review_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the rating question waits a week, not until the next app open', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final day0 = DateTime(2026, 12, 29);
    expect(await PlayStoreReviewDialog.isDue(prefs, day0), isFalse);
    expect(await PlayStoreReviewDialog.isDue(prefs, day0.add(const Duration(days: 6))), isFalse);
    expect(await PlayStoreReviewDialog.isDue(prefs, day0.add(const Duration(days: 7))), isTrue);
  });
}
