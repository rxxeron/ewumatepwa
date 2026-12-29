import 'package:ewumate/core/services/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('min_build (A6)', () {
    test('reads app_config update_info.min_build', () {
      expect(AppUpdateService.minBuildOf(null), isNull);
      expect(AppUpdateService.minBuildOf({'key': 'update_info', 'value': {}}), isNull);
      expect(AppUpdateService.minBuildOf({'key': 'update_info', 'value': {'min_build': 62}}), 62);
      expect(AppUpdateService.minBuildOf({'key': 'update_info', 'value': '{"min_build": "63"}'}), 63);
    });

    test('prefers the sync_check value over app_config', () {
      final row = {'key': 'update_info', 'value': {'min_build': 62}};
      expect(AppUpdateService.effectiveMinBuild(serverValue: '70', updateInfoRow: row), 70);
      expect(AppUpdateService.effectiveMinBuild(serverValue: null, updateInfoRow: row), 62);
      expect(AppUpdateService.effectiveMinBuild(serverValue: '', updateInfoRow: null), isNull);
    });

    test('compares against the current build number', () {
      expect(AppUpdateService.isBelowMinBuild('61', 62), isTrue);
      expect(AppUpdateService.isBelowMinBuild('62', 62), isFalse);
      expect(AppUpdateService.isBelowMinBuild('61', null), isFalse);
      expect(AppUpdateService.isBelowMinBuild('', 62), isFalse);
    });
  });
}
