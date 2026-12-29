import 'package:flutter_test/flutter_test.dart';
import 'package:ewumate/features/semester_progress/semester_options.dart';

void main() {
  group('studentSemesterOptions', () {
    test('lists every semester the student has, deduplicated, newest first', () {
      final options = studentSemesterOptions(
        [
          {'semester_code': 'Fall 2022'},
          {'semester': 'spring2023'},
          {'semester_code': 'SUMMER_2023'},
          {'semester_code': 'fall2023'},
          {'semester': 'Fall 2023'},
          {'semester_code': '2024-spring'},
          {'semester_code': 'Summer 2024'},
          {'semester_code': 'Fall2024'},
          {'semester_code': null},
          {'semester_code': ''},
          {'other': 'x'},
        ],
        current: 'fall 2026',
        next: 'Spring 2027',
      );
      expect(options, [
        'spring2027',
        'fall2026',
        'fall2024',
        'summer2024',
        'spring2024',
        'fall2023',
        'summer2023',
        'spring2023',
        'fall2022',
      ]);
    });

    test('keeps the current semester even with no rows', () {
      expect(studentSemesterOptions(const [], current: 'Fall 2026'), ['fall2026']);
      expect(studentSemesterOptions(const []), isEmpty);
    });

    test('unknown terms go last', () {
      expect(
        studentSemesterOptions([
          {'semester_code': 'winter2025'},
          {'semester_code': 'Spring 2025'},
        ]),
        ['spring2025', 'winter2025'],
      );
    });
  });

  test('semesterLabel shows one consistent form', () {
    expect(semesterLabel('fall2026'), 'Fall 2026');
    expect(semesterLabel('fall 2026'), 'Fall 2026');
    expect(semesterLabel('FALL_2026'), 'Fall 2026');
    expect(semesterLabel('2026-summer'), 'Summer 2026');
  });
}
