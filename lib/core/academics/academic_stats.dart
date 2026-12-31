/// Academic statistics computed on the device from synced rows (audit A4/C8).
///
/// This replaces reading the server-derived `semester_summaries`,
/// `semester_analytics` and `profiles.cgpa / total_credits_earned`, which the
/// server rebuilds with triggers on every write. The rules follow the server's
/// `recalculate_academic_stats`:
/// - a grade counts toward GPA when it is a letter grade or F/F*;
/// - a grade earns credits unless it is F, F*, W, I, X, NC, U, R, ONGOING or PLANNED;
/// - term GPA uses every GPA grade of the term (an F pulls it down);
/// - CGPA uses the best attempt per course (EWU retake policy): a later
///   attempt replaces an earlier one when its grade point is higher, or when
///   it passes and the earlier one did not. ENG100 and ENG7100 are one course.
library;

import '../models/semester_analytics.dart';
import '../models/semester_summary.dart';
import '../utils/grade_helper.dart';
import '../utils/normalize.dart';

const _gpaGrades = {'A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D+', 'D', 'F', 'F*'};
const _notEarned = {'F', 'F*', 'W', 'I', 'X', 'NC', 'U', 'R', 'ONGOING', 'PLANNED', ''};

/// Same as the server's `public.is_gpa_grade`.
bool isGpaGrade(String? grade) => grade != null && _gpaGrades.contains(grade.trim().toUpperCase());

/// Same as the server's `public.is_earned_grade`.
bool isEarnedGrade(String? grade) => grade != null && !_notEarned.contains(grade.trim().toUpperCase());

double? _num(Object? v) => switch (v) {
      num n => n.toDouble(),
      String s => double.tryParse(s.trim()),
      _ => null,
    };

double _round2(double v) => (v * 100).roundToDouble() / 100;

/// Grade points from the `grade_scale` rows: policy -> grade -> point.
typedef GradeScale = Map<String, Map<String, double>>;

GradeScale gradeScaleFromRows(Iterable<Map<String, dynamic>> rows) {
  final out = <String, Map<String, double>>{};
  for (final r in rows) {
    final grade = '${r['grade'] ?? ''}'.trim().toUpperCase();
    final point = _num(r['point']);
    if (grade.isEmpty || point == null) continue;
    out.putIfAbsent('${r['policy'] ?? 'modern'}', () => {})[grade] = point;
  }
  return out;
}

/// One completed course, as the calculator reads it.
class _Attempt {
  final String code;
  final String grade;
  final double credits;
  final double point;
  bool get gpa => isGpaGrade(grade);
  bool get earned => isEarnedGrade(grade);
  const _Attempt(this.code, this.grade, this.credits, this.point);
}

/// Totals over everything completed so far.
class AcademicTotals {
  final double cgpa;
  final double creditsEarned;
  final int coursesCompleted;
  const AcademicTotals({required this.cgpa, required this.creditsEarned, required this.coursesCompleted});

  static const zero = AcademicTotals(cgpa: 0, creditsEarned: 0, coursesCompleted: 0);

  @override
  bool operator ==(Object other) =>
      other is AcademicTotals &&
      other.cgpa == cgpa &&
      other.creditsEarned == creditsEarned &&
      other.coursesCompleted == coursesCompleted;

  @override
  int get hashCode => Object.hash(cgpa, creditsEarned, coursesCompleted);

  @override
  String toString() => 'AcademicTotals(cgpa: $cgpa, credits: $creditsEarned, courses: $coursesCompleted)';
}

/// Result of [computeAcademicStats].
class AcademicStats {
  /// One summary per semester with completed courses, newest first.
  final List<SemesterSummary> summaries;
  final AcademicTotals totals;
  const AcademicStats(this.summaries, this.totals);
}

/// Per-semester summaries and running totals of [completedCourses] (rows of
/// `completed_courses` for [userId]). A row without `grade_point` gets one
/// from [scale] (or the default EWU scale) for its semester's policy.
AcademicStats computeAcademicStats(
  String userId,
  Iterable<Map<String, dynamic>> completedCourses, {
  GradeScale scale = const {},
}) {
  // Group by semester, keeping the first spelling seen for display.
  final bySem = <String, (String raw, List<_Attempt>, List<Map<String, dynamic>>)>{};
  for (final r in completedCourses) {
    if (r['user_id'] != null && r['user_id'] != userId) continue;
    final raw = '${r['semester_code'] ?? ''}';
    final key = normSemester(raw);
    if (key.isEmpty) continue;
    final grade = '${r['grade'] ?? ''}'.trim().toUpperCase();
    final credits = _num(r['credits']) ?? 0;
    final point = _num(r['grade_point']) ??
        scale[GradeHelper.getPolicyForSemester(key)]?[grade] ??
        GradeHelper.getGradePoint(grade, semesterCode: key);
    final entry = bySem.putIfAbsent(key, () => (raw, [], []));
    entry.$2.add(_Attempt(catalogCourse('${r['course_code'] ?? ''}'), grade, credits, point));
    entry.$3.add(r);
  }

  final keys = bySem.keys.toList()
    ..sort((a, b) {
      final oa = semesterOrder(a) ?? 0, ob = semesterOrder(b) ?? 0;
      return oa != ob ? oa.compareTo(ob) : a.compareTo(b);
    });

  final best = <String, _Attempt>{};
  final summaries = <SemesterSummary>[];
  var totals = AcademicTotals.zero;
  var courses = 0;

  for (final key in keys) {
    final (raw, attempts, rows) = bySem[key]!;
    final gpa = attempts.where((a) => a.gpa);
    final termCredits = gpa.fold<double>(0, (s, a) => s + a.credits);
    final termPoints = gpa.fold<double>(0, (s, a) => s + a.credits * a.point);
    final termEarned = attempts.where((a) => a.earned).fold<double>(0, (s, a) => s + a.credits);
    courses += attempts.where((a) => a.earned).length;

    for (final a in gpa) {
      final prev = best[a.code];
      if (prev == null || a.point > prev.point || (!prev.earned && a.earned)) best[a.code] = a;
    }
    final cumCredits = best.values.fold<double>(0, (s, a) => s + a.credits);
    final cumPoints = best.values.fold<double>(0, (s, a) => s + a.credits * a.point);
    final cumEarned = best.values.where((a) => a.earned).fold<double>(0, (s, a) => s + a.credits);
    final cgpa = cumCredits > 0 ? _round2(cumPoints / cumCredits) : 0.0;

    summaries.add(SemesterSummary(
      id: 'local:$userId:$key',
      userId: userId,
      semesterCode: raw,
      tgpa: termCredits > 0 ? _round2(termPoints / termCredits) : 0.0,
      cgpa: cgpa,
      creditsEarned: termEarned,
      totalCreditsEarned: cumEarned,
      courses: [
        for (final r in rows)
          {
            'code': r['course_code'],
            'grade': r['grade'],
            'credits': _num(r['credits']),
            'grade_point': _num(r['grade_point']),
          },
      ],
    ));
    totals = AcademicTotals(cgpa: cgpa, creditsEarned: cumEarned, coursesCompleted: courses);
  }

  return AcademicStats(summaries.reversed.toList(), totals);
}

/// Live view of one semester (replaces the server's `semester_analytics` row).
///
/// [creditsOf] gives a course's credits (from `course_metadata.credit_val`).
/// [requiredCredits] is the program's `total_degree_credits` (130 if unknown).
SemesterAnalytics computeSemesterAnalytics({
  required String userId,
  required String semesterCode,
  required Iterable<Map<String, dynamic>> completedCourses,
  required Iterable<Map<String, dynamic>> enrollments,
  required double? Function(String courseCode) creditsOf,
  double? requiredCredits,
  GradeScale scale = const {},
}) {
  final sem = normSemester(semesterCode);
  final mine = [
    for (final r in completedCourses)
      if (r['user_id'] == null || r['user_id'] == userId) r,
  ];
  final thisSem = mine.where((r) => normSemester('${r['semester_code'] ?? ''}') == sem);
  final others = mine.where((r) => normSemester('${r['semester_code'] ?? ''}') != sem);

  final term = computeAcademicStats(userId, thisSem, scale: scale);
  final before = computeAcademicStats(userId, others, scale: scale).totals;
  final all = computeAcademicStats(userId, mine, scale: scale).totals;

  final taken = <String>{};
  var takenCredits = 0.0;
  for (final e in enrollments) {
    if (e['user_id'] != null && e['user_id'] != userId) continue;
    if (normSemester('${e['semester_code'] ?? ''}') != sem) continue;
    final code = normCourse('${e['course_code'] ?? ''}');
    if (code.isEmpty || !taken.add(catalogCourse(code))) continue;
    takenCredits += creditsOf(code) ?? creditsOf(catalogCourse(code)) ?? 0;
  }

  final required = requiredCredits ?? 130;
  final left = required - (before.creditsEarned + takenCredits);
  return SemesterAnalytics(
    id: 'local:$userId:$sem',
    userId: userId,
    semesterCode: sem,
    liveSgpa: term.summaries.isEmpty ? 0.0 : term.summaries.first.tgpa,
    liveCgpa: all.cgpa,
    requiredCredit: required,
    completedCredit: before.creditsEarned,
    takenInThisSem: takenCredits,
    creditsLeft: left > 0 ? left : 0,
  );
}
