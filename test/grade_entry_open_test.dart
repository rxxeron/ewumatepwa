import 'package:flutter_test/flutter_test.dart';
import 'package:ewumate/features/auth/auth_providers.dart';

void main() {
  final sem = {'grade_submission_start': '2026-12-23', 'grade_submission_deadline': '2026-12-26'};
  test('grade entry opens the day after the deadline', () {
    expect(gradeEntryOpen(sem, DateTime(2026, 12, 24, 10)), isFalse);
    expect(gradeEntryOpen(sem, DateTime(2026, 12, 26, 23, 59)), isFalse);
    expect(gradeEntryOpen(sem, DateTime(2026, 12, 27)), isTrue);
  });
  test('falls back to the start date, and stays closed without dates', () {
    expect(gradeEntryOpen({'grade_submission_start': '2026-12-23'}, DateTime(2026, 12, 24)), isTrue);
    expect(gradeEntryOpen({}, DateTime(2027)), isFalse);
    expect(gradeEntryOpen(null, DateTime(2027)), isFalse);
  });
}
