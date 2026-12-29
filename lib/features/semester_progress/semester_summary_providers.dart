import '../../core/utils/course_utils.dart';
import 'package:ewumate/core/academics/academic_stats_providers.dart';
import 'package:ewumate/core/utils/normalize.dart';
import '../../core/repositories/academic_data_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/models/semester_summary.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/core/repositories/progress_repository.dart';
import 'package:ewumate/core/repositories/scholarship_repository.dart';
import 'package:ewumate/core/models/semester_course_marks.dart';
import 'package:ewumate/core/utils/grade_helper.dart';
import 'package:ewumate/core/models/grade_scale.dart';
import 'package:ewumate/core/data/repos/local_writer.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/models/models/scholarship_rule_model.dart';
import 'package:ewumate/core/repositories/course_repository.dart';
import 'package:ewumate/core/repositories/dashboard_repository.dart';

class AcademicYear {
  final int yearNumber;
  final List<SemesterSummary> semesters;

  AcademicYear({required this.yearNumber, required this.semesters});

  double get totalCreditsEarned =>
      semesters.fold(0.0, (acc, s) => acc + (s.creditsEarned ?? 0.0));

  double get cgpa {
    if (semesters.isEmpty) return 0.0;
    return semesters.last.cgpa ?? 0.0;
  }
}

final userScholarshipPolicyProvider = FutureProvider<ScholarshipRule?>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;

  final profile = await ref
      .watch(profileRepositoryProvider)
      .getProfile(user.id);
  if (profile == null || profile.programCode == null) return null;

  // Assuming programId in DB matches programCode or we use 'like' in repo
  return ref.watch(
    scholarshipPolicyProvider(
      profile.programCode!,
      admittedSemester: profile.admittedSemester,
    ).future,
  );
});

final academicYearsFutureProvider = FutureProvider<List<AcademicYear>>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return [];

  final profile = await ref
      .watch(profileRepositoryProvider)
      .getProfile(user.id);
  if (profile == null) return [];

  final summaries = await ref.watch(allSemesterSummariesProvider.future);

  int getSemOrder(String semId) {
    if (semId.length < 5) return 0;
    final year = int.tryParse(semId.substring(semId.length - 4)) ?? 0;
    final sem = semId.substring(0, semId.length - 4);
    int sVal = 0;
    if (sem.toLowerCase() == 'spring') sVal = 1;
    if (sem.toLowerCase() == 'summer') sVal = 2;
    if (sem.toLowerCase() == 'fall') sVal = 3;
    return year * 10 + sVal;
  }

  final sorted = List<SemesterSummary>.from(summaries)
    ..sort(
      (a, b) => getSemOrder(
        (a as dynamic).semesterCode as String,
      ).compareTo(getSemOrder((b as dynamic).semesterCode as String)),
    );

  final track = profile.track ?? 'tri_semester';
  final bool isFallPhrm =
      CourseUtils.isBiTrack(track) &&
      (profile.admittedSemester?.toLowerCase().startsWith('fall') ?? false);

  // Filter out semesters that are effectively empty (no credits and no TGPA)
  // unless it's the current active semester (which we want to see in the grouping)
  final String? runningCode = ref.watch(currentSemesterCodeProvider).value;
  final filteredSorted = sorted.where((s) => 
    (s.creditsEarned ?? 0.0) > 0 || 
    (s.tgpa ?? 0.0) > 0 || 
    (s.semesterCode == runningCode)
  ).toList();

  // If the running semester isn't in summaries yet, we still need to account for it in the grouping
  bool runningIncluded = filteredSorted.any((s) => s.semesterCode == runningCode);
  if (!runningIncluded && runningCode != null) {
    // Add a dummy summary for the ongoing semester to ensure Year grouping accounts for it
    filteredSorted.add(SemesterSummary(
      id: 'ongoing',
      userId: user.id,
      semesterCode: runningCode,
      creditsEarned: 0.0,
      tgpa: 0.0,
      cgpa: (await ref.watch(academicTotalsProvider.future)).cgpa,
    ));
    // Re-sort to maintain chronological order
    filteredSorted.sort(
      (a, b) => getSemOrder(
        (a as dynamic).semesterCode as String,
      ).compareTo(getSemOrder((b as dynamic).semesterCode as String)),
    );
  }

  List<AcademicYear> years = [];
  int currentYearIndex = 1;
  List<SemesterSummary> currentGroup = [];

  for (var s in filteredSorted) {
    currentGroup.add(s);

    // Dynamic group size: Fall PHRM Year 1 = 3, Year 2+ = 2. Others = track-based.
    int targetSize = (CourseUtils.isBiTrack(track)) ? 2 : 3;
    if (isFallPhrm && currentYearIndex == 1) targetSize = 3;

    if (currentGroup.length == targetSize) {
      years.add(
        AcademicYear(
          yearNumber: currentYearIndex,
          semesters: List.from(currentGroup),
        ),
      );
      currentYearIndex++;
      currentGroup.clear();
    }
  }

  // Only add the final group if it contains actual data
  if (currentGroup.isNotEmpty) {
    years.add(
      AcademicYear(
        yearNumber: currentYearIndex,
        semesters: List.from(currentGroup),
      ),
    );
  }

  return years;
});

/// A model to represent a scholarship award for a particular year.
class ScholarshipAward {
  final int forYear;
  final String tier;
  final double waiver;
  final String reason;

  ScholarshipAward({
    required this.forYear,
    required this.tier,
    required this.waiver,
    required this.reason,
  });
}

/// Detects and calculates any scholarship awards based on completed years.
final awardedScholarshipProvider = FutureProvider<List<ScholarshipAward>>((
  ref,
) async {
  final years = await ref.watch(academicYearsFutureProvider.future);
  final policy = await ref.watch(userScholarshipPolicyProvider.future);
  if (policy == null || years.isEmpty) return [];

  List<ScholarshipAward> awards = [];

  for (var ay in years) {
    // A scholarship is typically evaluated after a FULL year (all semesters completed)
    // and applied to the NEXT year.
    // We check if the year met the credit threshold (e.g. 30 for Tri-sem, 24 for Bi-sem)
    // Use the dynamic policy values directly
    final requiredCredits = policy.annualCreditsRequired;

    if (ay.totalCreditsEarned >= requiredCredits) {
      String tier = '';
      double waiver = 0.0;

      final yearCgpa = ay.cgpa;
      if (yearCgpa >= policy.tierMerit100Min) {
        tier = 'Merit 100%';
        waiver = policy.waiverMerit100;
      } else if (yearCgpa >= policy.tierDeansListMin) {
        tier = "Dean's List";
        waiver = policy.waiverDeansList;
      } else if (yearCgpa >= policy.tierMedhaLalonMin) {
        tier = 'Medha Lalon';
        waiver = policy.waiverMedhaLalon;
      }

      if (tier.isNotEmpty) {
        awards.add(
          ScholarshipAward(
            forYear: ay.yearNumber + 1,
            tier: tier,
            waiver: waiver,
            reason: 'Year ${ay.yearNumber}: CGPA ${yearCgpa.toStringAsFixed(2)}, ${ay.totalCreditsEarned.toStringAsFixed(0)} credits',
          ),
        );
      }
    }
  }

  return awards;
});

/// A state provider to hold the goal grades entered by the user.
/// It initializes from the database and persists changes back to semester_course_marks.
final goalGradesProvider =
    StateNotifierProvider<GoalGradesNotifier, Map<String, String>>((ref) {
      return GoalGradesNotifier(ref);
    });

class GoalGradesNotifier extends StateNotifier<Map<String, String>> {
  final Ref ref;
  GoalGradesNotifier(this.ref) : super({}) {
    _init();
  }

  void _init() {
    ref.listen(currentSemesterMarksProvider, (prev, next) {
      if (next is AsyncData<List<SemesterCourseMarks>>) {
        final Map<String, String> goals = {};
        for (var m in next.value) {
          if (m.gradeGoal != null) {
            goals[normCourse(m.courseCode)] = m.gradeGoal!;
          }
        }
        // Update state but preserve existing keys if next list is partial (though unlikely here)
        state = {...state, ...goals};
      }
    }, fireImmediately: true);
  }

  Future<void> updateGoal(String courseCode, String grade) async {
    final normalizedCode = normCourse(courseCode);
    // Keep both raw and normalized in state to guarantee UI lookups never miss
    state = {...state, courseCode: grade, normalizedCode: grade};

    // Persist to DB
    final marks = ref.read(currentSemesterMarksProvider).value ?? [];
    final courseMark = marks
        .where((m) => normCourse(m.courseCode) == normalizedCode)
        .firstOrNull;
    if (courseMark != null) {
      final updated = courseMark.copyWith(gradeGoal: grade);
      await ref.read(progressRepositoryProvider).updateCourseMarks(updated);

      // Update analytics by refetching from db to trigger UI refresh.
      // Supabase's `trg_calculate_live_projection` calculates the latest values securely.
      ref.invalidate(currentAnalyticsProvider);
    }
  }
}

/// A state provider to hold the selected scholarship target.
final scholarshipTargetProvider =
    StateNotifierProvider<ScholarshipTargetNotifier, String?>((ref) {
      return ScholarshipTargetNotifier(ref);
    });

class ScholarshipTargetNotifier extends StateNotifier<String?> {
  final Ref ref;
  ScholarshipTargetNotifier(this.ref) : super(null) {
    _init();
  }

  void _init() {
    ref.listen(currentProfileFutureProvider, (prev, next) {
      if (next is AsyncData<Profile?>) {
        state = next.value?.scholarshipStatus;
      }
    }, fireImmediately: true);
  }

  Future<void> updateTarget(String target) async {
    state = target;
    final profile = await ref.read(currentProfileFutureProvider.future);
    if (profile != null) {
      final updated = profile.copyWith(scholarshipStatus: target);
      await ref.read(profileRepositoryProvider).updateProfile(updated);
      ref.invalidate(currentProfileFutureProvider);
      ref.invalidate(currentAnalyticsProvider);
    }
  }
}

/// Calculates the projected SGPA for the current semester based on goal grades.
final projectedSGPAProvider = Provider<double>((ref) {
  final goals = ref.watch(goalGradesProvider);
  final currentMarksAsync = ref.watch(currentSemesterMarksProvider);
  final allCoursesAsync = ref.watch(allCoursesProvider);

  final marks = currentMarksAsync.value ?? [];
  final allMetadata = allCoursesAsync.value ?? [];

  if (marks.isEmpty) return 0.0;

  double totalPoints = 0.0;
  double totalCredits = 0.0;

  for (var course in marks) {
    final cleanCode = normCourse(course.courseCode);
    final meta = allMetadata
        .where((m) => normCourse(m.code) == cleanCode)
        .firstOrNull;
    final credits = meta?.creditVal ?? 3.0;

    final policy = GradeHelper.getPolicyForSemester(course.semesterCode);
    final scale = ref.watch(gradePointMapProvider(policy)).value;

    // Check both normalized and raw code
    String goalGrade = goals[cleanCode] ?? goals[course.courseCode] ?? course.gradeGoal ?? 'A';

    double gradePoint = 0.0;
    if (scale != null && scale.containsKey(goalGrade)) {
      gradePoint = scale[goalGrade]!;
    } else {
      // Fallback to GradeHelper with accurate semester policy
      gradePoint = GradeHelper.getGradePoint(
        goalGrade,
        semesterCode: course.semesterCode,
      );
    }

    totalPoints += (gradePoint * credits);
    totalCredits += credits;
  }

  if (totalCredits == 0) return 0.0;
  return totalPoints / totalCredits;
});

/// Calculates the projected CGPA combining past CGPA and predicted SGPA with retake replacement.
final currentEnrolledCreditsProvider = Provider<double>((ref) {
  final profile = ref.watch(userProfileProvider).value;
  return profile?.enrolledCredits ?? 0.0;
});

final projectedCGPAProvider = FutureProvider<double>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return 0.0;

  final profile = await ref
      .watch(profileRepositoryProvider)
      .getProfile(user.id);
  if (profile == null) return 0.0;

  final marks = ref.watch(currentSemesterMarksProvider).value ?? [];
  final goals = ref.watch(goalGradesProvider);
  final allMetadata = ref.watch(allCoursesProvider).value ?? [];
  final summaries = ref.watch(allSemesterSummariesProvider).value ?? [];

  // If no enrolled marks, return current CGPA
  final totals = await ref.watch(academicTotalsProvider.future);
  if (marks.isEmpty) return totals.cgpa;

  // 1. Gather all past completed courses across completed semester summaries
  final academicState = ref.watch(academicStateProvider).value;
  final runningCode = academicState?.currentSemesterCode;
  final nextCode = academicState?.nextSemesterCode;

  final completedSummaries = summaries.where(
    (s) => normSemester(s.semesterCode) != normSemester(runningCode) &&
        normSemester(s.semesterCode) != normSemester(nextCode),
  ).toList();

  // Map of best past attempts for each course: courseCode -> {point, credits, grade}
  final Map<String, Map<String, dynamic>> pastBestAttempts = {};
  for (var sem in completedSummaries) {
    final semCourses = sem.courses;
    for (var c in semCourses) {
      if (c is Map) {
        final code = normCourse((c['code'] ?? c['course_code'] ?? '').toString());
        final grade = (c['grade'] ?? '').toString();
        final credits = double.tryParse(c['credits']?.toString() ?? '') ?? 3.0;
        final point = double.tryParse((c['grade_point'] ?? c['point'])?.toString() ?? '') ?? GradeHelper.getGradePoint(grade, semesterCode: sem.semesterCode);

        final isNonGpa = ['W', 'I', 'P', 'S', 'U', 'R', 'Ongoing', 'Planned'].contains(grade);
        if (!isNonGpa && code.isNotEmpty) {
          if (!pastBestAttempts.containsKey(code) || point > (pastBestAttempts[code]!['point'] as double)) {
            pastBestAttempts[code] = {'point': point, 'credits': credits, 'grade': grade};
          }
        }
      }
    }
  }

  // 2. Base points and credits from historical data (or profile fallback)
  double basePoints = 0.0;
  double baseCredits = 0.0;

  if (pastBestAttempts.isNotEmpty) {
    for (var entry in pastBestAttempts.values) {
      basePoints += (entry['point'] as double) * (entry['credits'] as double);
      baseCredits += (entry['credits'] as double);
    }
  } else {
    // Fallback: derive from the totals (computed, or the profile's values)
    baseCredits = totals.creditsEarned;
    basePoints = totals.cgpa * baseCredits;
  }

  // 3. Process current enrolled courses with goal grades, applying retake replacement
  double projectedTotalPoints = basePoints;
  double projectedTotalCredits = baseCredits;

  for (var course in marks) {
    final cleanCode = normCourse(course.courseCode);
    final meta = allMetadata
        .where((m) => normCourse(m.code) == cleanCode)
        .firstOrNull;
    final credits = meta?.creditVal ?? 3.0;

    final policy = GradeHelper.getPolicyForSemester(course.semesterCode);
    final scale = ref.watch(gradePointMapProvider(policy)).value;

    final goalGrade = goals[cleanCode] ?? goals[course.courseCode] ?? course.gradeGoal ?? 'A';
    double gradePoint = 0.0;
    if (scale != null && scale.containsKey(goalGrade)) {
      gradePoint = scale[goalGrade]!;
    } else {
      gradePoint = GradeHelper.getGradePoint(goalGrade, semesterCode: course.semesterCode);
    }

    if (pastBestAttempts.containsKey(cleanCode)) {
      // Course is a retake! Replace old attempt if new grade is better or according to EWU retake policy
      final oldAttempt = pastBestAttempts[cleanCode]!;
      final oldPoint = oldAttempt['point'] as double;
      final oldCredits = oldAttempt['credits'] as double;

      // Subtract old points & credits, add new points & credits
      projectedTotalPoints = projectedTotalPoints - (oldPoint * oldCredits) + (gradePoint * credits);
      projectedTotalCredits = projectedTotalCredits - oldCredits + credits;
    } else {
      // First time taking this course
      projectedTotalPoints += (gradePoint * credits);
      projectedTotalCredits += credits;
    }
  }

  return projectedTotalCredits > 0 ? (projectedTotalPoints / projectedTotalCredits) : 0.0;
});

/// Stable FutureProvider for the current user's profile to prevent StreamBuilder flicker
final currentProfileFutureProvider = FutureProvider<Profile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return ref.watch(profileRepositoryProvider).getProfile(user.id);
});

/// Gets the total credits earned in the current ongoing academic year.
final currentYearEarnedCreditsProvider = FutureProvider<double>((ref) async {
  final years = await ref.watch(academicYearsFutureProvider.future);
  if (years.isEmpty) return 0.0;

  // The last academic year in the list is the current one
  return years.last.totalCreditsEarned;
});

/// All grade_scale rows, from the local database (scope `reference`); network
/// only before the first sync.
final _gradeScaleRowsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(localRowsProvider(('grade_scale', null))); // re-read when the scale syncs
  final rows = await ref.watch(academicDataRepositoryProvider).gradeScale();
  // A policy the server does not have yet (the Spring 2027 'revised' scale)
  // comes from the built-in table, so it works before the server is updated.
  final served = {for (final r in rows) r['policy']};
  return [
    ...rows,
    for (final policy in GradeHelper.markCutoffs.keys)
      if (!served.contains(policy))
        for (final grade in GradeHelper.gradesFor(policy))
          {
            'grade': grade,
            'policy': policy,
            'point': GradeHelper.getGradePoint(grade, dynamicScale: policy == 'modern'
                ? GradeHelper.defaultModernScale
                : GradeHelper.defaultLegacyScale),
            'min_score': GradeHelper.minMarksFor(grade, policy),
          },
  ];
});

Future<List<Map<String, dynamic>>> _policyRows(Ref ref, String policy) async =>
    (await ref.watch(_gradeScaleRowsProvider.future)).where((r) => r['policy'] == policy).toList();

/// Grade -> point for a policy.
final gradePointMapProvider = FutureProvider.family<Map<String, double>, String>((ref, policy) async {
  return {
    for (final row in await _policyRows(ref, policy))
      if (row['point'] != null) '${row['grade']}': (row['point'] as num).toDouble(),
  };
});

/// Grade -> minimum score for a policy.
final gradeScaleMapProvider = FutureProvider.family<Map<String, double>, String>((ref, policy) async {
  return {
    for (final row in await _policyRows(ref, policy))
      if (row['min_score'] != null) '${row['grade']}': (row['min_score'] as num).toDouble(),
  };
});

/// The full list of grade scale entries.
final gradeScaleListProvider = FutureProvider<List<GradeScale>>((ref) async {
  return (await ref.watch(_gradeScaleRowsProvider.future)).map(GradeScale.fromJson).toList();
});