import 'package:ewumate/core/utils/marks_needed.dart';
import 'package:ewumate/core/utils/normalize.dart';
import 'package:ewumate/features/semester_progress/controllers/course_marks_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  MarksNeeded m(String g, double got, double of, {String policy = 'revised'}) =>
      MarksNeeded(grade: g, policy: policy, obtained: got, evaluated: of);

  test('what is needed for a goal, on the scale of the semester', () {
    expect(m('B', 31, 45).sentence, 'You need 49 of the last 55 for a B.');
    expect(m('B', 31, 45, policy: 'modern').sentence, 'You need 29 of the last 55 for a B.');
    expect(m('A', 0, 0).sentence, 'Add a mark to see what you need for an A.');
    expect(m('D', 62, 70).sentence, 'You already have enough for a D.');
    expect(m('A-', 38.5, 42).short, 'Need 48.5 of the last 58');
  });

  test('a goal out of reach names the best grade that is left', () {
    expect(m('A', 31, 45).possible, isFalse);
    expect(m('A', 31, 45).short, 'Not possible now. B+ needs 52 of 55');
    expect(m('A', 20, 90).short, 'Not possible now');
    expect(m('A', 71, 100).sentence, 'An A is not possible now. You already have a C.');
  });

  test('classes that can be missed, or must be attended', () {
    expect(const AttendanceRoom(9, 10).sentence, 'You can miss 2 more and stay above 75%.');
    expect(const AttendanceRoom(3, 4).sentence, 'Missing the next class takes you below 75%.');
    expect(const AttendanceRoom(5, 10).sentence, 'Attend the next 10 classes to get back to 75%.');
    expect(const AttendanceRoom(0, 0).low, isFalse);
  });

  test('a finished semester is one before the running one', () {
    expect(isFinishedSemester('Summer2026', 'spring2027'), isTrue);
    expect(isFinishedSemester('Spring 2027', 'spring2027'), isFalse);
    expect(isFinishedSemester('summer2027', 'spring2027'), isFalse);
    expect(isFinishedSemester('Summer2026', null), isFalse);
  });

  group('course marks', () {
    WidgetsFlutterBinding.ensureInitialized();
    CourseMarksController c(Map<String, dynamic> d, {String sem = 'Spring2027'}) =>
        CourseMarksController(initialData: d, semesterCode: sem, onStateChanged: () {});

    test('only parts with a mark count as marked, a zero does', () {
      final x = c({
        'dist_mid': 25, 'dist_final': 40, 'dist_quiz': 20, 'dist_assignment': 15,
        'obt_mid': 0, 'obt_quizzes': [7, 6], 'quiz_strategy': 'sum_all', 'grade_goal': 'B',
      });
      expect(x.getTotalOutline(), 100);
      expect(x.marksNeeded.evaluated, 45);
      expect(x.marksNeeded.obtained, 13);
    });

    test('from Spring 2027 a final exam below 30% is flagged', () {
      final d = {'dist_final': 40, 'obt_final': 11};
      expect(c(d).finalTooLow, isTrue);
      expect(c({...d, 'obt_final': 12}).finalTooLow, isFalse);
      expect(c(d, sem: 'Fall2026').finalTooLow, isFalse);
    });

    test('typing changes what counts as unsaved', () {
      final x = c({'dist_mid': 25});
      final before = x.typed;
      x.obtMidCtrl.text = '18';
      expect(x.typed, isNot(before));
      x.obtMidCtrl.text = '';
      expect(x.typed, before);
    });
  });
}
