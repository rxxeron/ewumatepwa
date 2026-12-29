import 'package:ewumate/core/models/grade_scale.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/models/task.dart';
import 'package:ewumate/core/providers/feature_flag_provider.dart';
import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/app_feedback.dart';
import 'package:ewumate/core/widgets/glass_kit.dart';
import 'package:ewumate/core/widgets/screen_lock_gate.dart';
import 'package:ewumate/features/course_browser/presentation/providers/course_browser_providers.dart';
import 'package:ewumate/features/dashboard/dashboard_logic.dart';
import 'package:ewumate/features/dashboard/exception_repository.dart';
import 'package:ewumate/features/notifications/presentation/reminder_settings_screen.dart';
import 'package:ewumate/features/onboarding/course_history_screen.dart';
import 'package:ewumate/features/onboarding/data/onboarding_repository.dart';
import 'package:ewumate/features/onboarding/presentation/onboarding_screen.dart';
import 'package:ewumate/features/onboarding/program_selection_screen.dart';
import 'package:ewumate/features/profile/presentation/feedback_sheet.dart';
import 'package:ewumate/features/schedule/presentation/widgets/add_manual_class_sheet.dart';
import 'package:ewumate/features/schedule/presentation/widgets/cancel_class_sheet.dart';
import 'package:ewumate/features/semester_progress/semester_summary_providers.dart';
import 'package:ewumate/features/tasks/presentation/widgets/add_task_bottom_sheet.dart';
import 'package:ewumate/features/tutorials/data/tutorial_model.dart';
import 'package:ewumate/features/tutorials/presentation/tutorials_screen.dart';
import 'package:ewumate/features/update/update_required_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

class _Setup implements OnboardingRepository {
  bool broken = false;
  Map<String, Map<String, String>>? saved;

  @override
  Future<Map<String, dynamic>> getActiveSemesterConfig() async =>
      {'track': 'tri_semester', 'current_semester_code': 'spring2027'};
  @override
  Future<List<String>> getAllSemesters({required String semesterType}) async =>
      ['Fall2025', 'Spring2026', 'Summer2026', 'Fall2026', 'Spring2027', 'Summer2027'];
  @override
  Future<List<String>> fetchSemesters() async => ['spring2027', 'fall2026', 'summer2026', 'spring2026', 'fall2025'];
  @override
  Future<List<Map<String, dynamic>>> fetchDepartments() async => [
        {'name': 'Computer Science and Engineering', 'track': 'tri_semester', 'programs': [
          {'id': 'ICE', 'title': 'B.Sc. in ICE'},
          {'id': 'CSE', 'title': 'B.Sc. in CSE'},
        ]},
        {'name': 'Pharmacy', 'track': 'bi_semester', 'programs': [{'id': 'BPHARM', 'title': 'Bachelor of Pharmacy'}]},
      ];
  @override
  Future<Map<String, dynamic>> fetchUserProfile() async => {
        'admitted_semester': 'Fall2025',
        'department_name': 'Computer Science and Engineering',
        'program_code': 'ICE',
      };
  @override
  Future<List<Map<String, dynamic>>> fetchCompletedCourses() async => broken
      ? throw Exception('offline')
      : [
          {'course_code': 'CSE103', 'semester_code': 'fall2025', 'grade': 'A'},
          {'course_code': 'MAT101', 'semester_code': 'fall2025', 'grade': 'A-'},
          {'course_code': 'ENG101', 'semester_code': 'spring2026', 'grade': 'B+'},
        ];
  @override
  Future<List<Map<String, dynamic>>> fetchActiveEnrollments() async => [
        {'course_code': 'ICE217', 'section_id': 's', 'section': '2', 'semester_code': 'spring2027'},
        // Waiting for its grade, and planned for later: neither is finished.
        {'course_code': 'PHY109', 'section_id': 'x', 'section': '1', 'semester_code': 'fall2026'},
        {'course_code': 'ICE251', 'section_id': 'y', 'section': '1', 'semester_code': 'summer2027'},
      ];
  @override
  Future<List<Map<String, dynamic>>> fetchCourseCatalog({String? semester, bool isCurrent = false, String searchQuery = ''}) async => [
        for (final (c, n) in const [
          ('CSE103', 'Structured Programming'),
          ('MAT101', 'Calculus I'),
          ('ENG101', 'Basic English'),
          ('PHY109', 'Physics I'),
        ])
          if (c.toLowerCase().contains(searchQuery.toLowerCase())) {'code': c, 'name': n, 'credit_val': 3},
      ];
  @override
  Future<void> saveCourseHistory(Map<String, Map<String, String>> history, List<String> enrolledIds, String runningSemester,
      {List<Map<String, dynamic>>? enrolledCourseDetails}) async {
    saved = {for (final e in history.entries) e.key: {...e.value}};
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Exceptions implements ExceptionRepository {
  final calls = <String>[];
  @override
  Future<void> addCancellation(String date, String courseCode, {bool pendingMakeup = false, String? sessionType}) async =>
      calls.add('cancel $courseCode $date $sessionType');
  @override
  Future<void> addMakeupClass({required String date, required String courseCode, required String courseName,
      required String startTime, required String endTime, required String room, String? faculty}) async =>
      calls.add('makeup $courseCode $startTime-$endTime $room');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// A sheet as it stands on a page.
Widget sheet(Widget child) => Builder(
      builder: (context) => Scaffold(
        backgroundColor: const Color(0xFF777777),
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: context.ewuColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: Padding(padding: const EdgeInsets.only(top: 16), child: child),
          ),
        ),
      ),
    );

Tutorial video(String id, String title, {bool first = false}) => Tutorial(
    id: id, title: title, youtubeUrl: 'https://example.com/$id', isFeatured: first, createdAt: DateTime(2026),
    description: 'Two minutes, step by step');

void main() {
  setUpAll(loadBundledFonts);
  late _Setup repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({'tutorial_welcome_tour_v1': true});
    repo = _Setup();
  });
  List<dynamic> setup() => [
        onboardingRepositoryProvider.overrideWith((_) => repo),
        gradeScaleListProvider.overrideWith((_) async => <GradeScale>[]),
        screenLocksProvider.overrideWith((_) => Stream.value(const ScreenLocksConfig())),
        screenLockUserIdsProvider.overrideWithValue(const []),
      ];

  group('editing courses', () {
    /// The editor on top of another page, so leaving it can be seen.
    Future<void> open(WidgetTester t) async {
      await pumpPhone(
        t,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const CourseHistoryScreen(isEditMode: true))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        overrides: setup(),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    testWidgets('leaving without a change saves nothing', (t) async {
      await open(t);
      expect(find.text('Structured Programming'), findsWidgets);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(repo.saved, isNull);
    });

    testWidgets('a page that could not load never saves', (t) async {
      repo.broken = true;
      await open(t);
      expect(find.text('Could not load your courses'), findsOneWidget);
      expect(find.text('Save changes'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(repo.saved, isNull);
    });

    testWidgets('a change asks on the way out; unfinished courses are not saved as finished', (t) async {
      await open(t);
      await t.tap(find.byTooltip('Remove MAT101'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Save your changes?'), findsOneWidget);
      expect(repo.saved, isNull);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(repo.saved, {
        'fall2025': {'CSE103': 'A'},
        'spring2026': {'ENG101': 'B+'},
        'spring2027': {'ICE217_Sec2': 'Ongoing'},
      });
    });
  });

  testWidgets("a page's own way back replaces leaving it", (t) async {
    var back = 0;
    Widget inner = EwuBack(onBack: () => back++, child: const FullGradientScaffold(body: Text('inner')));
    await pumpPhone(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => inner)),
          child: const Text('open'),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(back, 1);
    expect(find.text('inner'), findsOneWidget, reason: 'still on the page');
  });

  test('reminder times', () {
    expect(ownReminders([120, 60, 30, 15, 45, 999, 0]), [120, 45]);
    expect(ownReminders(null), isEmpty);
    expect(reminderText(90), '1 hour 30 minutes');
    expect([for (final m in [120, 60, 30, 15]) reminderClock('10:10 AM', m)], ['8:10', '9:10', '9:40', '9:55']);
    expect(reminderClock('1:30 PM', 45), '12:45');
  });

  testWidgets('a makeup for a lab cancels only the lab, and is as long', (t) async {
    final ex = _Exceptions();
    var done = false;
    await pumpPhone(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showAppSheet<void>(
              context,
              builder: (_) => AddManualClassSheet(
                enrolledCourses: const [{'code': 'ICE217', 'name': 'Digital Electronics', 'faculty': 'ARN', 'room': '534'}],
                originalCancelCode: 'ICE217', originalCancelDateStr: '2027-02-15', sessionType: 'Lab', minutes: 120,
                exceptionRepo: ex, onSaved: () async => done = true,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save makeup'));
    await t.pumpAndSettle();
    expect(find.text('Choose the date.'), findsOneWidget);
    expect(ex.calls, isEmpty);
    await t.tap(find.text('Choose').first);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.text('Choose'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('Ends at 12:10 PM.'), findsOneWidget);
    await t.tap(find.text('Save makeup'));
    await t.pumpAndSettle();
    expect(ex.calls, ['makeup ICE217 10:10 AM-12:10 PM 534', 'cancel ICE217 2027-02-15 Lab']);
    expect(done, isTrue);
  });

  Widget step(OnboardingStepId id, Widget Function(OnboardingFlow) child) =>
      OnboardingScreen(initialStep: id, stepBuilder: (_, flow) => child(flow));
  screens('setup_program', () => step(OnboardingStepId.program, (_) => ProgramSelectionScreen(embedded: true, onDone: (_) {})),
      overrides: setup0(() => repo), then: (_) async => expect(find.text('Fall 2025'), findsOneWidget));
  screens('setup_courses', () => step(OnboardingStepId.courses, (_) => const CourseHistoryScreen(embedded: true)),
      overrides: setup0(() => repo), then: (_) async => expect(find.text('Next semester'), findsOneWidget));

  screens('task_sheet', () => sheet(AddTaskBottomSheet(
        existingTask: Task(id: '1', userId: 'u', title: 'Assignment 1', courseCode: 'ICE217', type: 'Assignment',
            dueDate: DateTime(2027, 2, 25, 23, 59), isCompleted: false, createdAt: DateTime(2027)))),
      overrides: [userEnrollmentsProvider.overrideWith((_) async => ['ICE217', 'ICE245', 'MAT205', 'ENG102', 'GEN226'])],
      then: (_) async => expect(find.text('Thu, 25 Feb'), findsOneWidget));
  screens('cancel_sheet', () => sheet(CancelClassSheet(
        day: DateTime(2027, 2, 15),
        item: ScheduleItem(courseCode: 'ICE217', courseName: 'Digital Electronics', sessionType: 'Lab', day: 'Monday',
            startTime: '10:10 AM', endTime: '12:10 PM', room: '534', faculty: 'ARN', id: '1'))));
  screens('add_class', () => sheet(AddManualClassSheet(
        enrolledCourses: const [
          {'code': 'ICE217', 'name': 'Digital Electronics', 'room': '534'},
          {'code': 'ICE245', 'name': 'Algorithms', 'room': '108'},
          {'code': 'MAT205', 'name': 'Linear Algebra', 'room': '218'},
        ],
        exceptionRepo: _Exceptions(), onSaved: () async {})), then: (t) async {
    await t.ensureVisible(find.text('217'));
    await t.pumpAndSettle();
    await t.tap(find.text('217'));
    await t.pumpAndSettle();
    expect(find.text('534'), findsOneWidget);
  });

  testWidgets('adding a class without courses says what to do', (t) async {
    await pumpPhone(t, sheet(AddManualClassSheet(enrolledCourses: const [], exceptionRepo: _Exceptions(), onSaved: () async {})));
    expect(find.text('No courses this semester'), findsOneWidget);
    expect(find.text('Add class'), findsNothing);
  });

  final threads = [
    {'id': '1', 'message': 'My Tuesday lab shows the wrong room.', 'status': 'pending', 'created_at': '2026-12-20T10:00:00Z',
      'feedback_comments': [{'is_admin': true, 'comment': 'Thank you. It is fixed now.', 'created_at': '2026-12-21T10:00:00Z'}]},
    {'id': '2', 'message': 'Idea: show the bus times', 'status': 'resolved', 'created_at': '2026-12-01T10:00:00Z', 'feedback_comments': []},
  ];
  final feedback = <dynamic>[
    myFeedbackProvider.overrideWith((_) async => threads),
    appVersionProvider.overrideWith((_) async => '1.3.0 (63)'),
  ];
  screens('feedback', () => sheet(const FeedbackSheet()), overrides: feedback, then: (t) async {
    await t.ensureVisible(find.text('Send'));
    await t.pumpAndSettle();
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(find.text('Write a few words first.'), findsOneWidget);
  });
  screens('feedback_history', () => sheet(const FeedbackSheet(openHistory: true)), overrides: feedback, then: (t) async {
    await t.tap(find.textContaining('wrong room'));
    await t.pumpAndSettle();
    expect(find.text('Thank you. It is fixed now.'), findsOneWidget);
    expect(find.text('Answered'), findsOneWidget);
  });

  screens('reminders', () => const ReminderSettingsScreen(), overrides: [
    userProfileProvider.overrideWith((_) => Stream.value(const Profile(id: 'u', reminderSettings: {'ICE217': [120, 60, 30, 15]}))),
    reminderCoursesProvider.overrideWith((_) async => const <ReminderCourse>[
          (code: 'ICE217', name: 'Digital Electronics', start: '10:10 AM'),
          (code: 'ICE245', name: 'Algorithms', start: null),
          (code: 'MAT205', name: 'Linear Algebra', start: '1:30 PM'),
        ]),
  ], then: (_) async {
    expect(find.text('4 reminders before class'), findsOneWidget);
    expect(find.text('8:10   9:10   9:40   9:55', skipOffstage: false), findsOneWidget);
  });
  screens('help', () => const TutorialsScreen(), overrides: [
    tutorialsProvider.overrideWith((_) async => [video('b', 'Sync with the portal'), video('a', 'Set up your semester', first: true)]),
  ], then: (t) async {
    await t.ensureVisible(find.text('How is my CGPA worked out?'));
    await t.pumpAndSettle();
    await t.tap(find.text('How is my CGPA worked out?'));
    await t.pumpAndSettle();
    expect(find.textContaining('only your best grade counts'), findsOneWidget);
  });
  screens('update', () => const UpdateRequiredScreen());
}

/// [setup] for [screens], which asks for its overrides before the test starts.
List<dynamic> setup0(_Setup Function() repo) => [
      onboardingRepositoryProvider.overrideWith((_) => repo()),
      gradeScaleListProvider.overrideWith((_) async => <GradeScale>[]),
      screenLocksProvider.overrideWith((_) => Stream.value(const ScreenLocksConfig())),
      screenLockUserIdsProvider.overrideWithValue(const []),
    ];
