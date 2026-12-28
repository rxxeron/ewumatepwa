import 'package:ewumate/core/utils/grade_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('policy by semester', () {
    expect(GradeHelper.getPolicyForSemester('Summer2023'), 'legacy');
    expect(GradeHelper.getPolicyForSemester('Fall2026'), 'modern');
    expect(GradeHelper.getPolicyForSemester('Spring 2027'), 'revised');
    expect(GradeHelper.getPolicyForSemester('fall2028'), 'revised');
  });

  test('revised cutoffs (EWU notice 26-611)', () {
    String g(double m) => GradeHelper.gradeForMarks(m, policy: 'revised');
    expect(g(95), 'A+');
    expect(g(94.9), 'A');
    expect(g(87), 'A-');
    expect(g(83), 'B+');
    expect(g(80), 'B');
    expect(g(77), 'B-');
    expect(g(73), 'C+');
    expect(g(70), 'C');
    expect(g(67), 'C-');
    expect(g(63), 'D+');
    expect(g(60), 'D');
    expect(g(59.9), 'F');
  });

  test('revised final under 30% fails the course', () {
    expect(GradeHelper.gradeForMarks(85, policy: 'revised', finalObtained: 10, finalMax: 35), 'F');
    expect(GradeHelper.gradeForMarks(85, policy: 'revised', finalObtained: 10.5, finalMax: 35), 'B+');
    expect(GradeHelper.gradeForMarks(85, policy: 'modern', finalObtained: 0, finalMax: 40), 'A+');
  });

  test('revised points equal the legacy scale', () {
    expect(GradeHelper.getGradePoint('A', semesterCode: 'Spring2027'), 4.0);
    expect(GradeHelper.getGradePoint('C-', semesterCode: 'Spring2027'), 1.7);
    expect(GradeHelper.getGradePoint('A', semesterCode: 'Fall2026'), 3.75);
    expect(GradeHelper.isGPAGrade('D+', semesterCode: 'Spring2027'), isTrue);
  });
}
