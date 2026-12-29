import 'package:ewumate/features/faculty_directory/presentation/widgets/review_sheet/review_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReviewDraft quiz policy', () {
    test('a new review defaults to 4 quizzes, best N-1', () {
      final d = ReviewDraft.from(null, currentSemester: 'Fall 2026');
      expect(d.quizCount, '4');
      expect(d.quizGradingStyle, 'best_n_minus_1');
      expect(d.quizFrequency, '4 Quizzes • Best 3 of 4 (Best N-1)');
      expect(d.semesterTitle, 'Fall 2026');
    });

    test('stored labels read back to the same choice', () {
      expect(ReviewDraft.parseQuizStyle('2 Quizzes • Best 1 of 2 (Best N-1)'), 'best_n_minus_1');
      expect(ReviewDraft.parseQuizStyle('3 Quizzes • Best 1 of 3'), 'best_1');
      expect(ReviewDraft.parseQuizStyle('5 Quizzes • Sum of All'), 'sum_all');
      expect(ReviewDraft.parseQuizCount('No Quizzes'), '0');
      expect(ReviewDraft.parseQuizCount('6+ Quizzes • Average of All'), '6+');
      expect(ReviewDraft.parseQuizCount('1 Quiz • Counted Directly'), '1');
    });

    test('changing count or style rebuilds the label', () {
      final d = ReviewDraft.from(null, currentSemester: '')
        ..quizCount = '3'
        ..quizGradingStyle = 'average_all'
        ..syncQuizFrequency();
      expect(d.quizFrequency, '3 Quizzes • Average of All');
      d
        ..quizCount = '0'
        ..syncQuizFrequency();
      expect(d.quizFrequency, 'No Quizzes');
    });
  });

  test('toReview trims text, drops "Prefer not to say" and upper-cases codes', () {
    final d = ReviewDraft.from(null, currentSemester: 'Fall 2026')
      ..courseCode = ' cse106 '
      ..gradeReceived = 'Prefer not to say'
      ..examTips = '   '
      ..note = ' good ';
    final r = d.toReview(existing: null, facultyInitials: 'abc', facultyName: null);
    expect(r.courseCode, 'CSE106');
    expect(r.facultyInitials, 'ABC');
    expect(r.gradeReceived, isNull);
    expect(r.examPrepTips, isNull);
    expect(r.reviewNote, 'good');
    expect(r.averageRating, d.overall);
  });
}
