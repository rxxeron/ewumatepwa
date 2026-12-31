import 'package:ewumate/core/utils/course_utils.dart';
import 'package:ewumate/core/utils/grade_helper.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normSemester matches sync.norm_semester and flips year-first', () {
    for (final s in ['Fall 2026', 'FALL_2026', 'fall-2026', ' fall2026 ', '2026 Fall', '2026-fall']) {
      expect(normSemester(s), 'fall2026', reason: s);
    }
    expect(normSemester(null), '');
    expect(normSemester('Summer 2024'), 'summer2024');
  });

  test('normCourse matches sync.norm_course', () {
    for (final c in ['CSE 101', 'cse101', 'CSE-101', 'cse_101', ' CSE101 ']) {
      expect(normCourse(c), 'CSE101', reason: c);
    }
    expect(normCourse(null), '');
  });

  test('semesterOrder sorts terms chronologically', () {
    expect(semesterOrder('Spring 2026'), 20261);
    expect(semesterOrder('summer2026'), 20262);
    expect(semesterOrder('FALL_2026'), 20263);
    expect(semesterOrder('winter2026'), isNull);
    expect(GradeHelper.getSemesterValue('Fall2025'), 20253);
    expect(GradeHelper.getSemesterValue('nonsense'), 0);
  });

  test('semesterLabel shows one form', () {
    expect(semesterLabel('fall2026'), 'Fall 2026');
    expect(semesterLabel('SPRING_2027'), 'Spring 2027');
    expect(semesterLabel('Unknown'), 'Unknown');
  });

  test('CourseUtils builds on the same rules', () {
    expect(CourseUtils.areEquivalent('CSE-101', 'cse 7101'), isTrue);
    expect(CourseUtils.semesterTable('courses', 'Fall 2026'), 'courses_fall2026');
  });

  test('catalogCourse matches public.catalog_course: both codes of a course are one', () {
    for (final (a, b) in const [
      ('ENG7100', 'ENG100'), ('eng 100', 'ENG100'), ('ACT9521', 'ACT521'), ('GEN7226', 'GEN226'), ('CSE103', 'CSE103'),
      ('CE7100', 'CE7100'), ('PHRM7203', 'PHRM7203'), ('PHRM7101-L', 'PHRM7101L'), ('LAW0421-101', 'LAW0421-101'),
    ]) {
      expect(catalogCourse(a), b, reason: a);
    }
    expect(catalogCourse(null), '');
  });
}
