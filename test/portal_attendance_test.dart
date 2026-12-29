import 'package:ewumate/features/attendance/portal_attendance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('portal classes overwrite their keys, hand-marked others stay', () {
    final before = {
      'dates': {'2026-12-01_Theory': 'missed', '2026-12-03_Lab': 'joined'},
      'types': {'2026-12-01_Theory': 'Theory', '2026-12-03_Lab': 'Lab'},
    };
    final out = mergePortalAttendance(before, [
      {'date': '2026-12-01', 'type': 'Theory', 'status': 'joined'},
      {'date': '2026-12-08', 'type': 'Lab', 'status': 'missed'},
      {'date': '', 'type': 'Lab', 'status': 'joined'},
      {'date': '2026-12-09', 'type': 'Lab', 'status': 'weird'},
    ], summary: {'total': 2}, syncedAt: DateTime.utc(2026, 12, 19));

    expect(out['dates'], {
      '2026-12-01_Theory': 'joined',
      '2026-12-03_Lab': 'joined',
      '2026-12-08_Lab': 'missed',
    });
    expect(out['types']['2026-12-08_Lab'], 'Lab');
    expect(out['portal'], {'total': 2, 'synced_at': '2026-12-19T00:00:00.000Z'});
    expect(before['dates']!.length, 2, reason: 'input is not changed');
  });
}
