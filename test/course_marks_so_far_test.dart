import 'package:ewumate/core/models/semester_course_marks.dart';
import 'package:flutter_test/flutter_test.dart';

SemesterCourseMarks _marks({double? mid, double? fin, List<double> quizzes = const []}) => SemesterCourseMarks(
      id: '1',
      userId: 'u',
      semesterCode: 'Spring2027',
      courseCode: 'CSE101',
      obtMid: mid,
      obtFinal: fin,
      obtQuizzes: quizzes,
    );

void main() {
  test('a course is judged only on the marks given so far', () {
    // 27 of 30 in the mid and nothing else yet: doing well, not "27 of 100".
    final m = _marks(mid: 27);
    expect(m.percentSoFar, closeTo(90, 0.01));
    expect(m.needsWork, isFalse);
  });

  test('below the pass mark so far needs work', () {
    expect(_marks(mid: 15).needsWork, isTrue);
    expect(_marks(mid: 18).needsWork, isFalse); // exactly 60%
  });

  test('no marks yet is not a problem', () {
    expect(_marks().percentSoFar, isNull);
    expect(_marks().needsWork, isFalse);
  });
}
