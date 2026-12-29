import 'package:ewumate/core/academics/academic_stats_providers.dart';
import 'package:ewumate/core/models/academic_state.dart';
import 'package:ewumate/core/models/course_metadata.dart';
import 'package:ewumate/core/models/grade_scale.dart';
import 'package:ewumate/core/models/models/scholarship_rule_model.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/models/semester_course_marks.dart';
import 'package:ewumate/core/models/semester_summary.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/repositories/course_repository.dart';
import 'package:ewumate/core/repositories/dashboard_repository.dart';
import 'package:ewumate/core/repositories/progress_repository.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/onboarding_overlay.dart';
import 'package:ewumate/core/widgets/primitives/ewu_stats.dart';
import 'package:ewumate/features/academics/degree/widgets/degree_academic_history_list.dart';
import 'package:ewumate/features/academics/degree/widgets/degree_hero_card.dart';
import 'package:ewumate/features/academics/degree/widgets/degree_milestones_card.dart';
import 'package:ewumate/features/results/presentation/grade_entry_screen.dart';
import 'package:ewumate/features/semester_progress/controllers/course_marks_controller.dart';
import 'package:ewumate/features/semester_progress/semester_summary_providers.dart';
import 'package:ewumate/features/semester_progress/semester_summary_screen.dart';
import 'package:ewumate/features/semester_progress/widgets/attendance_sessions_tab.dart';
import 'package:ewumate/features/semester_progress/widgets/detail/course_marks_input_tab.dart';
import 'package:ewumate/features/semester_progress/widgets/detail/course_outline_setup_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

Widget page(Widget body) => Builder(
    builder: (context) => Scaffold(backgroundColor: context.ewuColors.bg, body: SafeArea(child: body)));

CourseMarksController linear() => CourseMarksController(
      semesterCode: 'Spring2027',
      onStateChanged: () {},
      initialData: {
        'course_code': 'MAT205', 'dist_mid': 25, 'dist_final': 40, 'dist_quiz': 20, 'dist_assignment': 15,
        'obt_mid': 18, 'obt_quizzes': [7, 6], 'quiz_strategy': 'sum_all', 'grade_goal': 'B',
      },
    );

SemesterCourseMarks course(String code, String name, {double? mid, List<double> quizzes = const [], String goal = 'A-'}) =>
    SemesterCourseMarks(
        id: code, userId: 'u', semesterCode: 'Spring2027', courseCode: code, courseName: name, distMid: 25, distFinal: 40,
        distQuiz: 20, distAssignment: 15, obtMid: mid, obtQuizzes: quizzes, quizStrategy: 'sum_all', gradeGoal: goal);

SemesterSummary sem(String code, double tgpa, double cgpa, List<(String, String)> courses) => SemesterSummary(
      id: code, userId: 'u', semesterCode: code, tgpa: tgpa, cgpa: cgpa, creditsEarned: 13,
      courses: [for (final (c, g) in courses) {'code': c, 'grade': g}],
    );

final summaries = [
  sem('spring2025', 3.52, 3.52, [('CSE103', 'A'), ('MAT101', 'A-'), ('ENG101', 'B+')]),
  sem('summer2025', 3.61, 3.57, [('PHY109', 'A'), ('ICE109', 'A+')]),
  sem('fall2025', 3.70, 3.61, [('CHE109', 'A'), ('ICE107', 'B')]),
  sem('fall2026', 3.92, 3.81, [('ICE204', 'A+'), ('CSE205', 'A'), ('MAT104', 'C+')]),
];

const names = {'ICE204': 'Electronic Devices', 'CSE205': 'Data Structures', 'MAT104': 'Calculus II'};

void main() {
  setUpAll(loadBundledFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({'tutorial_screen_semester_summary': true});
    OnboardingOverlay.resetSession();
  });

  screens('marks', () => page(CourseMarksInputTab(marksController: linear(), onMarksChanged: () {}, onOpenSetup: () {})),
      then: (_) async => expect(find.text('You need 49 of the last 55 for a B.'), findsOneWidget));
  screens('setup', () => page(CourseOutlineSetupTab(marksController: linear(), onStrategyChanged: (_) {})));
  screens(
    'marks_empty',
    () => page(CourseMarksInputTab(
        marksController: CourseMarksController(semesterCode: 'Spring2027', onStateChanged: () {}, initialData: {}),
        onMarksChanged: () {},
        onOpenSetup: () {})),
  );
  screens(
    'attendance',
    () => page(AttendanceSessionsTab(
      isLoading: false,
      errorMessage: '',
      sessions: [
        AttendanceSession(DateTime(2027, 2, 15), 'Theory'),
        AttendanceSession(DateTime(2027, 2, 10), 'Theory'),
        AttendanceSession(DateTime(2027, 2, 10), 'Lab'),
        AttendanceSession(DateTime(2027, 2, 8), 'Theory'),
        AttendanceSession(DateTime(2027, 2, 3), 'Theory'),
      ],
      // The older plain-date key next to it must not answer for the lab.
      markedDates: const {'2027-02-10_Theory': 'joined', '2027-02-10': 'joined', '2027-02-08': 'missed', '2027-02-03': 'cancelled'},
      onRetry: () {},
      onAddMakeup: () {},
      onStatusChanged: (_, __) {},
    )),
    then: (_) async {
      expect(find.text('Attended'), findsOneWidget);
      expect(find.byTooltip('I was there on Wednesday, 10 February'), findsOneWidget, reason: 'the lab is still open');
    },
  );

  final results = <dynamic>[
    currentProfileFutureProvider.overrideWith((_) async => const Profile(id: 'u', scholarshipStatus: 'Merit 100%')),
    userScholarshipPolicyProvider.overrideWith((_) async =>
        ScholarshipRule(id: 1, programId: 'ICE', programName: 'ICE', annualCreditsRequired: 30, degreeCreditsRequired: 140)),
    academicTotalsProvider.overrideWith((_) async => const AcademicTotals(cgpa: 3.81, creditsEarned: 78, coursesCompleted: 26)),
    academicStateProvider.overrideWith((_) async => const AcademicState(track: 'tri_semester', currentSemesterCode: 'Spring2027', nextSemesterCode: 'Summer2027')),
    allSemesterSummariesProvider.overrideWith((_) => Stream.value(summaries)),
    currentAnalyticsProvider.overrideWith((_) async => null),
    projectedCGPAProvider.overrideWith((_) async => 3.82),
    projectedSGPAProvider.overrideWithValue(3.95),
    currentEnrolledCreditsProvider.overrideWithValue(14),
    currentSemesterMarksProvider.overrideWith((_) => Stream.value([
          course('ICE217', 'Digital Electronics', mid: 23, quizzes: [9, 9]),
          course('ENG102', 'Composition and Communication', goal: 'A'),
          course('MAT205', 'Linear Algebra', mid: 18, quizzes: [7, 6]),
        ])),
    academicYearsFutureProvider.overrideWith((_) async => [
          AcademicYear(yearNumber: 1, semesters: summaries.sublist(0, 3)),
          AcademicYear(yearNumber: 2, semesters: summaries.sublist(3)),
        ]),
    awardedScholarshipProvider.overrideWith((_) async =>
        [ScholarshipAward(forYear: 2, tier: "Dean's List", waiver: 50, reason: 'Year 1: CGPA 3.81, 40 credits')]),
  ];
  for (final (tab, label) in [('Overview', '3.82'), ('Courses', 'Not possible now. B+ needs 52 of 55'), ('Grades', '95 and above'), ('Awards', 'You qualify for 50% off')]) {
    screens('results_${tab.toLowerCase()}', () => const SemesterSummaryScreen(), overrides: results, then: (t) async {
      await t.ensureVisible(find.widgetWithText(Tab, tab));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(Tab, tab));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.textContaining(label), 200, scrollable: find.byType(Scrollable).last);
      if (tab == 'Overview' || tab == 'Awards') return;
      await t.pumpAndSettle();
    });
  }

  screens(
    'degree',
    () => page(ListView(padding: const EdgeInsets.all(20), children: [
      const DegreeHeroCard(earnedCredits: 78, requiredCredits: 140, coursesDone: 26, programName: 'B.Sc. in ICE', track: 'Tri-semester'),
      const SizedBox(height: 12),
      const EwuStatGrid([('78', 'credits done'), ('62', 'credits left'), ('6', 'semesters done'), ('about 5', 'semesters left')]),
      const EwuHeading('Milestones'),
      const DegreeMilestonesCard(progress: 0.56),
      const EwuHeading('Course history'),
      DegreeAcademicHistoryList(summaries: summaries.reversed.toList(), courseNames: names),
    ])),
  );
  testWidgets('a semester in the history opens to its courses', (tester) async {
    await pumpPhone(tester, page(SingleChildScrollView(child: DegreeAcademicHistoryList(summaries: summaries.reversed.toList(), courseNames: names))));
    await tester.tap(find.text('Fall 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Data Structures'), findsOneWidget);
    await capture(tester, 'degree_open');
  });

  final picked = <String, String>{'1': 'A', '2': 'A-'};
  screens(
    'final_grades',
    () => FinalGradesForm(
      courses: const [
        {'id': '1', 'course_code': 'ICE204', 'semester_code': 'fall2026'},
        {'id': '2', 'course_code': 'CSE205', 'semester_code': 'fall2026'},
        {'id': '3', 'course_code': 'MAT104', 'semester_code': 'fall2026'},
      ],
      scale: const <GradeScale>[],
      picked: picked,
      saving: false,
      onPick: (_, __) {},
      onSave: () {},
      onPortal: () {},
    ),
    overrides: [
      allCoursesProvider.overrideWith((_) async =>
          [for (final e in names.entries) CourseMetadata(code: e.key, name: e.value, creditVal: 3)]),
      cgpaWithGradesProvider.overrideWith((_, picks) async => picks == 'ICE204|fall2026|A\nCSE205|fall2026|A-' ? 3.81 : null),
    ],
    then: (_) async {
      expect(find.text('Fall 2026 grades'), findsOneWidget);
      expect(find.text('3.81'), findsOneWidget);
      expect(find.text('1 left to choose'), findsOneWidget);
    },
  );
}
