import 'package:ewumate/core/academics/academic_stats.dart';
import 'package:flutter_test/flutter_test.dart';

const uid = 'u1';

/// Rows shaped like `completed_courses` from the sync: mixed semester
/// spellings, a failed course retaken, a withdrawal, numeric strings.
final history = <Map<String, dynamic>>[
  {'id': '1', 'user_id': uid, 'course_code': 'CSE101', 'semester_code': 'Fall2022', 'grade': 'A', 'grade_point': 4.0, 'credits': 3},
  {'id': '2', 'user_id': uid, 'course_code': 'CSE 102', 'semester_code': 'Spring2023', 'grade': 'F', 'grade_point': 0, 'credits': 3},
  {'id': '3', 'user_id': uid, 'course_code': 'MAT101', 'semester_code': 'Spring 2023', 'grade': 'B+', 'grade_point': '3.3', 'credits': '3'},
  {'id': '4', 'user_id': uid, 'course_code': 'cse102', 'semester_code': 'Summer2023', 'grade': 'B', 'grade_point': 3.0, 'credits': 3},
  {'id': '5', 'user_id': uid, 'course_code': 'ENG101', 'semester_code': 'Summer2023', 'grade': 'W', 'grade_point': 0, 'credits': 3},
  // Another student's row never counts.
  {'id': '9', 'user_id': 'other', 'course_code': 'CSE101', 'semester_code': 'Fall2022', 'grade': 'F', 'grade_point': 0, 'credits': 3},
];

void main() {
  group('computeAcademicStats', () {
    final stats = computeAcademicStats(uid, history);

    test('one summary per semester, newest first, spellings merged', () {
      expect(stats.summaries.map((s) => s.semesterCode), ['Summer2023', 'Spring2023', 'Fall2022']);
      expect(stats.summaries[1].courses, hasLength(2));
    });

    test('term GPA counts an F; W counts for nothing', () {
      final bySem = {for (final s in stats.summaries) s.semesterCode: s};
      expect(bySem['Fall2022']!.tgpa, 4.0);
      expect(bySem['Spring2023']!.tgpa, 1.65); // (0*3 + 3.3*3) / 6
      expect(bySem['Summer2023']!.tgpa, 3.0); // W is not a GPA grade
      expect(bySem['Spring2023']!.creditsEarned, 3);
      expect(bySem['Summer2023']!.creditsEarned, 3);
    });

    test('CGPA uses the best attempt (retaken F replaced)', () {
      final bySem = {for (final s in stats.summaries) s.semesterCode: s};
      expect(bySem['Fall2022']!.cgpa, 4.0);
      expect(bySem['Spring2023']!.cgpa, 2.43); // (12 + 0 + 9.9) / 9
      expect(bySem['Summer2023']!.cgpa, 3.43); // (12 + 9 + 9.9) / 9
      expect(bySem['Summer2023']!.totalCreditsEarned, 9);
    });

    test('totals', () {
      expect(stats.totals, const AcademicTotals(cgpa: 3.43, creditsEarned: 9, coursesCompleted: 3));
    });

    test('a lower retake does not replace a better grade', () {
      final s = computeAcademicStats(uid, [
        {'course_code': 'CSE101', 'semester_code': 'Fall2022', 'grade': 'A', 'grade_point': 4.0, 'credits': 3},
        {'course_code': 'CSE101', 'semester_code': 'Spring2023', 'grade': 'C', 'grade_point': 2.0, 'credits': 3},
      ]);
      expect(s.totals.cgpa, 4.0);
      expect(s.totals.creditsEarned, 3);
    });

    test('missing grade_point comes from grade_scale for the semester policy', () {
      final rows = [
        {'course_code': 'CSE201', 'semester_code': 'Fall2024', 'grade': 'A-', 'grade_point': null, 'credits': 3},
      ];
      expect(computeAcademicStats(uid, rows).totals.cgpa, 3.5); // default modern scale
      final scale = gradeScaleFromRows([
        {'grade': 'A-', 'policy': 'modern', 'point': 3.6},
        {'grade': 'A-', 'policy': 'legacy', 'point': 3.7},
      ]);
      expect(computeAcademicStats(uid, rows, scale: scale).totals.cgpa, 3.6);
    });

    test('Spring 2027 grades use the revised points', () {
      final s = computeAcademicStats(uid, [
        {'user_id': uid, 'course_code': 'CSE301', 'semester_code': 'Spring2027', 'grade': 'A-', 'credits': 3},
        {'user_id': uid, 'course_code': 'CSE302', 'semester_code': 'Spring2027', 'grade': 'C-', 'credits': 3},
      ]);
      expect(s.totals.cgpa, 2.7); // (3.7 + 1.7) / 2
      expect(s.totals.creditsEarned, 6);
    });

    test('no rows -> zero totals', () {
      final s = computeAcademicStats(uid, const []);
      expect(s.summaries, isEmpty);
      expect(s.totals, AcademicTotals.zero);
    });
  });

  test('grade classes match the server', () {
    for (final g in ['A+', 'a', ' B- ', 'D', 'F', 'F*', 'C-']) {
      expect(isGpaGrade(g), isTrue, reason: g);
    }
    for (final g in ['W', 'I', 'P', 'S', '', null]) {
      expect(isGpaGrade(g), isFalse, reason: '$g');
    }
    expect(isEarnedGrade('D'), isTrue);
    expect(isEarnedGrade('P'), isTrue);
    for (final g in ['F', 'F*', 'W', 'I', 'X', 'NC', 'U', 'R', 'Ongoing', 'PLANNED', '', null]) {
      expect(isEarnedGrade(g), isFalse, reason: '$g');
    }
  });

  test('computeSemesterAnalytics: running semester from enrollments', () {
    final a = computeSemesterAnalytics(
      userId: uid,
      semesterCode: 'Fall 2026',
      completedCourses: history,
      enrollments: [
        {'user_id': uid, 'course_code': 'CSE301', 'semester_code': 'Fall2026'},
        {'user_id': uid, 'course_code': 'CSE 301', 'semester_code': 'fall2026'}, // duplicate
        {'user_id': uid, 'course_code': 'CSE302', 'semester_code': 'FALL_2026'},
        {'user_id': uid, 'course_code': 'CSE401', 'semester_code': 'Spring2027'}, // other semester
      ],
      creditsOf: (code) => {'CSE301': 3.0, 'CSE302': 1.5}[code],
      requiredCredits: 140,
    );
    expect(a.semesterCode, 'fall2026');
    expect(a.takenInThisSem, 4.5);
    expect(a.completedCredit, 9);
    expect(a.liveSgpa, 0);
    expect(a.liveCgpa, 3.43);
    expect(a.requiredCredit, 140);
    expect(a.creditsLeft, 126.5);
  });

  test('computeSemesterAnalytics: a semester with grades already in', () {
    final a = computeSemesterAnalytics(
      userId: uid,
      semesterCode: 'Spring2023',
      completedCourses: history,
      enrollments: const [],
      creditsOf: (_) => null,
    );
    expect(a.liveSgpa, 1.65);
    expect(a.completedCredit, 6); // CSE101 (Fall2022) + CSE102 retake (Summer2023)
    expect(a.requiredCredit, 130);
  });

  group('a course saved under its two codes', () {
    Map<String, dynamic> row(String code, String sem, String grade, double point) =>
        {'user_id': 'u', 'course_code': code, 'semester_code': sem, 'grade': grade, 'grade_point': point, 'credits': 3.0};

    test('counts once in CGPA and credits', () {
      final t = computeAcademicStats('u', [
        row('ENG100', 'fall2026', 'A', 3.75), row('ENG7100', 'fall2026', 'A', 3.75), row('MAT101', 'fall2026', 'B', 3.0),
      ]).totals;
      expect((t.cgpa, t.creditsEarned), (3.38, 6.0));
    });

    test('a retake under the other code replaces the F', () {
      final t = computeAcademicStats('u', [row('ENG7101', 'spring2026', 'F', 0), row('ENG101', 'fall2026', 'A', 3.75)]).totals;
      expect((t.cgpa, t.creditsEarned), (3.75, 3.0));
    });

    test('CE101 and CE7101 stay two courses', () {
      final t = computeAcademicStats('u', [row('CE101', 'fall2025', 'A', 3.75), row('CE7101', 'fall2026', 'A', 3.75)]).totals;
      expect(t.creditsEarned, 6.0);
    });
  });
}
