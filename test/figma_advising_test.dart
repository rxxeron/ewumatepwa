import 'dart:convert';

import 'package:ewumate/core/models/course_metadata.dart';
import 'package:ewumate/core/models/course_section.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/providers/feature_flag_provider.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/repositories/course_repository.dart';
import 'package:ewumate/core/services/advising_sniper_service.dart';
import 'package:ewumate/core/services/portal_service.dart';
import 'package:ewumate/core/widgets/onboarding_overlay.dart';
import 'package:ewumate/core/widgets/screen_lock_gate.dart';
import 'package:ewumate/core/web/session_passwords.dart';
import 'package:ewumate/features/advising/advising_run.dart';
import 'package:ewumate/features/advising/presentation/advising_sniper_screen.dart';
import 'package:ewumate/features/advising/presentation/widgets/sniper/advising_choices_page.dart';
import 'package:ewumate/features/advising/presentation/widgets/sniper/sniper_combinations.dart';
import 'package:ewumate/features/auth/auth_providers.dart';
import 'package:ewumate/features/course_browser/course_sections.dart';
import 'package:ewumate/features/course_browser/presentation/course_browser_screen.dart';
import 'package:ewumate/features/course_browser/presentation/providers/course_browser_providers.dart';
import 'package:ewumate/features/services/presentation/portal_sync/portal_sync_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

const _prefs = 'ewumate_advising_sniper_offline_v3';

Map<String, dynamic> sec(String n, String teacher, String timing, {int? left = 9}) =>
    {'section': n, 'section_id': 7, 'faculty': teacher, 'timing': timing, 'available': left, 'capacity': '30/40'};

final catalog = [
  {'course_code': 'CSE302', 'title': 'Database Systems', 'sections': [
    sec('2', 'DMZ', 'MW 3:10PM-4:40PM', left: 4),
    sec('3', 'DMZ', 'S 1:30PM-3:00PM, T 1:30PM-3:00PM', left: 11),
    sec('1', 'TIS', 'ST 8:30AM-10:00AM', left: 0),
  ]},
  {'course_code': 'CSE302 LAB', 'title': 'Database Systems Lab', 'sections': [sec('2', 'DMZ', 'R 8:00AM-10:00AM')]},
  {'course_code': 'ICE251', 'title': 'Signals and Systems', 'sections': [sec('2', 'ARN', 'MW 10:10AM-11:40AM')]},
  {'course_code': 'GEN210', 'title': 'Bangladesh Studies', 'sections': [sec('1', 'FHQ', 'ST 8:30AM-10:00AM')]},
];

Map<String, dynamic> plan({DateTime? start, String owner = 'u', Map<String, dynamic> extra = const {}}) => {
      'owner': owner,
      'student_id': '2025-1-50-000',
      'credits_completed': 78,
      'catalog_courses': catalog,
      'course_preferences': {
        'CSE302': [sec('2', 'DMZ', 'MW 3:10PM-4:40PM'), sec('3', 'DMZ', 'ST 1:30PM-3:00PM')],
        'ICE251': [sec('2', 'ARN', 'MW 10:10AM-11:40AM')],
      },
      if (start != null) 'scheduled_time': '${start.toIso8601String().split('.').first}+06:00',
      ...extra,
    };

class _Service implements AdvisingSniperService {
  final calls = <String>[];
  Map<String, dynamic> status = {'state': 'BURST_ACTIVE'};

  @override
  Future<Map<String, dynamic>> loadSniperConfig({String? studentId}) async => {'found': false};
  @override
  Future<Map<String, dynamic>> jobStatus(String jobId) async => status;
  @override
  Future<Map<String, dynamic>> cancelJob(String jobId) async {
    calls.add('cancel');
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    final name = '${i.memberName}'.split('"')[1];
    calls.add(name);
    return Future.value({'job_id': 'j', 'state': name == 'armTieredSniper' ? 'DORMANT_STEALTH' : 'BURST_ACTIVE'});
  }
}

PortalEnrolledCourse portal(String code, String section, String teacher, List<String> days, {bool dropped = false}) =>
    PortalEnrolledCourse(
      courseCode: code, section: section, credits: 3, timing: '', room: '', facultyName: '', facultyInitial: teacher,
      facultyEmail: '', withdrawStatus: 'No', dropStatus: dropped ? 'Yes' : 'No',
      sessions: [for (final d in days) PortalCourseSession.fromJson({'day': d})],
    );

Map<String, dynamic> grade(String code, String semester, String grade, [num credits = 3]) =>
    {'course_code': code, 'semester_code': semester, 'grade': grade, 'grade_point': 3.5, 'credits': credits};

void main() {
  setUpAll(() {
    loadBundledFonts();
  });
  setUp(() {
    AdvisingPasswordStore.write('u', 'secret'); // Typed since the page was opened.
    SharedPreferences.setMockInitialValues({'tutorial_screen_course_browser': true});
    OnboardingOverlay.resetSession();
  });

  group('rules', () {
    test('portal times read like a sentence', () {
      expect(friendlyTiming('MW 8:30AM-10:00AM'), 'Mon, Wed 8:30 to 10:00 AM');
      expect(friendlyTiming('S 1:30PM-3:00PM, R 1:30PM-3:00PM'), 'Sun, Thu 1:30 to 3:00 PM');
      expect(friendlyTiming('R 08:00 AM-10:00 AM'), 'Thu 8:00 to 10:00 AM');
      expect(friendlyTiming('R 3:10PM-4:40PM, T 3:10PM-4:40PM'), 'Tue, Thu 3:10 to 4:40 PM');
      expect(friendlyTiming('TBA'), 'Time not announced');
      CourseSection n(String s) => CourseSection(id: s, section: s);
      expect([for (final s in inNumberOrder([n('10'), n('2'), n('1')])) s.section], ['1', '2', '10']);
      expect(friendlyTiming('by arrangement'), 'by arrangement');
    });

    test('countdown', () {
      expect(countdownText(const Duration(days: 2, hours: 23, minutes: 30)), '2d 23h 30m');
      expect(countdownText(const Duration(minutes: 5, seconds: 12)), '5m 12s');
    });

    test('each course of a run, from the server answers', () {
      final p = {
        'ICE251': [sec('2', 'ARN', '')],
        'CSE302': [sec('2', 'DMZ', ''), sec('3', 'DMZ', '')],
        'STA102': [sec('3', 'SKD', '')],
        'GEN210': [sec('1', 'FHQ', '')],
      };
      List<RunCourse> read(String state) => RunCourse.read(plan: p, state: state, enrolled: {
            'ICE251': {'section': '2'},
            'CSE302': {'section': '3'},
          }, results: {
            'STA102': {'status': 'FAILED', 'section': '3', 'message': 'Section is full'},
          });
      expect([for (final r in read('BURST_ACTIVE')) r.text],
          ['Got section 2', 'Section 2 was not free, got section 3', 'Section 3: Section is full', 'Up next']);
      expect([for (final r in read('FAILED')) r.step], [RunStep.done, RunStep.done, RunStep.failed, RunStep.failed]);
    });

    test('the log keeps what matters to a student', () {
      expect(
        [
          for (final l in readableLog([
            '[12:14:34] Manual advising started across 40 combination(s).',
            '[18:14:35.029] Pillar 1: Synchronizing with EWU portal server clock...',
            '[18:14:35.990] Already advised on portal: CSE246 Sec 1. Skipping these courses.',
            '[18:14:36.100] SUCCESS: ICE251 Sec 2 (Tier 1) -> Enrolled',
            '[18:14:36.200] FAILOVER (SECTION_FULL): CSE302 Sec 2 -> Section is full',
            '[18:14:37.000] MISSION ACCOMPLISHED: All target courses registered successfully!',
          ]))
            '${l.time} ${l.text}',
        ],
        [
          '18:14:34 Started',
          '18:14:35 Already on your portal: CSE246 section 1.',
          '18:14:36 ICE251 section 2 added',
          '18:14:36 CSE302 section 2: Section is full',
          '18:14:37 All courses added',
        ],
      );
    });

    test('a class at the same time on the same day is a clash', () {
      CourseSection s(String day, String from, String to) => CourseSection(
          id: '9', code: 'ENG102', section: '1', sessions: [CourseSession(day: day, startTime: from, endTime: to, faculty: 'FHQ')]);
      final mine = [
        {'course_code': 'ICE217', 'section': '3', 'section_id': null, 'timing': 'M 10:10 AM-11:40 AM, W 10:10 AM-11:40 AM'},
      ];
      expect(clashingCourse(s('W', '11:00 AM', '12:30 PM'), 'ENG102', mine), 'ICE217');
      expect(clashingCourse(s('T', '11:00 AM', '12:30 PM'), 'ENG102', mine), isNull);
      expect(clashingCourse(s('W', '11:40 AM', '1:10 PM'), 'ENG102', mine), isNull);
      expect(isEnrolledIn(mine.first, s('T', '', '')), isFalse, reason: 'section 1 is not section 3');
      expect(sectionTimes(s('W', '11:00 AM', '12:30 PM'), 'ENG102'), ['Wed 11:00 to 12:30 PM']);
    });
  });

  late _Service service;
  List<dynamic> overrides() => [
        advisingSniperServiceProvider.overrideWithValue(service),
        currentUserProvider.overrideWithValue(const User(id: 'u', appMetadata: {}, userMetadata: {}, aud: '', createdAt: '')),
        profileProvider.overrideWith((_) => Stream.value(const Profile(id: 'u', studentId: '2025-1-50-000'))),
        screenLocksProvider.overrideWith((_) => Stream.value(const ScreenLocksConfig())),
        screenLockUserIdsProvider.overrideWithValue(const []),
      ];
  void keep(Map<String, dynamic> data) => SharedPreferences.setMockInitialValues({_prefs: jsonEncode(data)});
  setUp(() => service = _Service());
  final later = bdtNow().add(const Duration(days: 2, hours: 23, minutes: 30, seconds: 40));

  Future<void> close(WidgetTester t) async => t.pumpWidget(const SizedBox());

  group('advising keeps students safe', () {
    testWidgets('a password an older version left as plain text is erased', (t) async {
      keep(plan(extra: {'password': 'my portal password'}));
      await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
      final kept = (await SharedPreferences.getInstance()).getString(_prefs)!;
      expect(kept, isNot(contains('my portal password')));
      expect(find.text('Your 2 courses'), findsOneWidget, reason: 'the plan itself stays');
      await close(t);
    });

    testWidgets("another student's plan on this phone is not shown", (t) async {
      keep(plan(owner: 'someone else'));
      await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
      expect(find.text('Connect your EWU portal'), findsOneWidget);
      await close(t);
    });

    testWidgets('no start time: turning it on asks for one and sends nothing', (t) async {
      // The time in the saved plan has passed.
      keep(plan(start: bdtNow().subtract(const Duration(days: 20))));
      await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
      await t.tap(find.text('Automation'));
      await t.pumpAndSettle();
      expect(find.text('When does your advising start?'), findsOneWidget);
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(service.calls, isEmpty);
      await close(t);
    });

    testWidgets('with a time ahead it is sent once, and can be turned off', (t) async {
      keep(plan(start: later));
      await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
      await t.tap(find.text('Automation'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch));
      await t.pump(const Duration(milliseconds: 300));
      expect(service.calls, ['armTieredSniper']);
      expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
      await t.tap(find.byType(Switch));
      await t.pump(const Duration(milliseconds: 300));
      expect(service.calls, ['armTieredSniper', 'cancel']);
      await t.pump(const Duration(seconds: 5));
      await close(t);
    });

    testWidgets('after a reload the password is asked for again and nothing is sent', (t) async {
      SessionPasswords.clear();
      keep(plan(start: later));
      await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
      expect(find.text('Your 2 courses'), findsOneWidget, reason: 'the plan itself stays');
      await t.tap(find.text('Automation'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(service.calls, isEmpty);
      expect(find.text('Type your portal password again to go on.'), findsOneWidget);
      await close(t);
    });

    testWidgets('starting now asks first', (t) async {
      keep(plan(start: later));
      await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
      await t.tap(find.text('Automation'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Start now'));
      await t.pumpAndSettle();
      await t.tap(find.text('Start now'));
      await t.pumpAndSettle();
      expect(find.textContaining('CSE302, ICE251'), findsOneWidget);
      await t.tap(find.text('Not now'));
      await t.pumpAndSettle();
      expect(service.calls, isEmpty);
      await close(t);
    });
  });

  testWidgets('a run is followed until it is over', (t) async {
    keep(plan(start: later));
    await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
    await t.tap(find.text('Automation'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Start now'));
    await t.pumpAndSettle();
    await t.tap(find.text('Start now'));
    await t.pumpAndSettle();
    service.status = {
      'state': 'BURST_ACTIVE',
      'enrolled': {'CSE302': {'section': '3'}},
      'course_results': {'ICE251': {'status': 'FAILED', 'section': '2', 'message': 'full, waiting for a seat'}},
      'logs': ['[09:00:02.100] T-20s Pre-flight', '[09:00:05.000] SUCCESS: CSE302 Sec 3 (Tier 2) -> Enrolled'],
    };
    await t.tap(find.text('Register now'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('1 of 2 courses done'), findsOneWidget);
    expect(find.text('Section 2 was not free, got section 3'), findsOneWidget);
    await capture(t, 'run_light');
    service.status = {
      'state': 'COMPLETED',
      'enrolled': {'CSE302': {'section': '3'}, 'ICE251': {'section': '2'}},
    };
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('2 of 2 courses done'), findsOneWidget);
    await t.tap(find.text('Back to my plan'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Save plan'), findsOneWidget);
    await close(t);
  });

  for (final (name, then) in <(String, Future<void> Function(WidgetTester))>[
    ('advising_list', (t) async {
      await t.tap(find.text('Database Systems'));
      await t.pumpAndSettle();
      expect(find.text('Lab: Thu 8:00 to 10:00 AM'), findsOneWidget);
      expect(find.text('Full', skipOffstage: false), findsWidgets);
    }),
    ('advising_auto', (t) async {
      await t.tap(find.text('Automation'));
      await t.pumpAndSettle();
      expect(find.text('2d 23h 30m'), findsOneWidget);
    }),
  ]) {
    for (final (label, dark, size, scale) in [
      ('light', false, const Size(390, 844), 1.0),
      ('dark', true, const Size(390, 844), 1.0),
      ('small', false, const Size(340, 640), 1.35),
    ]) {
      testWidgets('$name, $label', (t) async {
        keep(plan(start: bdtNow().add(const Duration(days: 2, hours: 23, minutes: 30, seconds: 40))));
        await pumpPhone(t, const AdvisingSniperScreen(), dark: dark, size: size, textScale: scale, overrides: overrides());
        await then(t);
        expect(t.takeException(), isNull);
        await capture(t, '${name}_$label');
        await close(t);
      });
    }
  }
  testWidgets('advising_connect', (t) async {
    await pumpPhone(t, const AdvisingSniperScreen(), overrides: overrides());
    expect(find.text('2025-1-50-000'), findsOneWidget);
    await t.tap(find.text('Load my courses'));
    await t.pump();
    await t.pumpAndSettle();
    await capture(t, 'advising_connect_light');
    await close(t);
  });
  screens('choices', () => AdvisingChoicesPage(buildRankedCombinations({
        'CSE302': [sec('2', 'DMZ', 'MW 3:10PM-4:40PM'), sec('3', 'DMZ', 'ST 1:30PM-3:00PM')],
        'ICE251': [sec('2', 'ARN', 'MW 10:10AM-11:40AM')],
      })), then: (_) async {
    expect(find.text('Choice 1'), findsOneWidget);
    expect(find.text('302'), findsWidgets);
  });

  screens('portal_start', () => PortalSyncStartView(
        studentId: TextEditingController(text: '2025-1-50-000'), password: TextEditingController(),
        problem: null, semesters: const [{'code': 'spring2027', 'title': 'Spring 2027'}],
        semester: const {'code': 'spring2027', 'title': 'Spring 2027'}, onSemester: (_) {},
        remember: false, onRemember: (_) {}, onStart: () {}));
  screens('portal_busy', () => const Scaffold(
      body: PortalSyncBusyView(title: 'Reading your portal', text: 'This can take half a minute.')));
  screens('portal_preview', () => PortalSyncPreviewView(
        result: PortalSyncResult(
          profile: PortalStudentProfile(studentId: '', fullName: '', email: '', programName: '', programCode: '',
              departmentName: '', departmentCode: '', admittedSemester: '', cgpa: 0, creditsEarned: 0, mentor: '', mentorEmail: ''),
          activeSemesterName: 'Spring 2027', activeSemesterId: 1, semesterCode: 'spring2027', degreeAreas: [],
          enrolledCourses: [
            portal('ICE217', '2', 'ARN', ['Wednesday', 'Monday']),
            portal('MAT205', '3', 'TBA', ['Monday']),
            portal('GEN226', '1', '', [], dropped: true),
          ],
        ),
        grades: [grade('MAT101', 'fall2026', 'A-'), grade('ENG101', 'fall2026', 'B+'), grade('CSE103', 'Summer 2026', 'A', 4.5)],
        timetable: true, onTimetable: (_) {}, history: true, onHistory: (_) {}, onSave: () {}, onBack: () {}),
      then: (_) async {
    expect(find.text('Section 2, ARN, Mon Wed'), findsOneWidget);
    expect(find.text('Dropped'), findsOneWidget);
    expect(find.text('3 finished courses'), findsOneWidget);
  });
  // As on a phone in the semester break: nothing advised yet, only past grades.
  screens('portal_only_grades', () => PortalSyncPreviewView(
        result: PortalSyncResult(
          profile: PortalStudentProfile(studentId: '', fullName: '', email: '', programName: '', programCode: '',
              departmentName: '', departmentCode: '', admittedSemester: '', cgpa: 0, creditsEarned: 0, mentor: '', mentorEmail: ''),
          activeSemesterName: 'Spring 2027', activeSemesterId: 1, semesterCode: 'spring2027', degreeAreas: [], enrolledCourses: [],
        ),
        grades: [grade('MAT101', 'fall2026', 'A-'), grade('ENG101', 'fall2026', 'B+'), grade('CSE103', 'Summer 2026', 'A', 4.5)],
        timetable: true, onTimetable: (_) {}, history: true, onHistory: (_) {}, onSave: () {}, onBack: () {}),
      then: (_) async => expect(find.text('Fall 2026'), findsOneWidget));

  test('the grade sheet is shown by semester, newest first', () {
    final s = gradesBySemester([grade('CSE103', 'Summer 2025', 'A'), grade('MAT101', 'spring2026', 'B'), grade('ENG101', 'Spring 2026', 'A')]);
    expect(s.map((e) => e.semester), ['Spring 2026', 'Summer 2025']);
    expect(s.first.courses.map((e) => e['course_code']), ['ENG101', 'MAT101']);
  });

  screens('portal_done', () => PortalSyncDoneView(courses: 5, grades: 26, onHome: () {}, onAgain: () {}),
      then: (_) async => expect(find.text('5 courses with teachers and 26 past grades are saved.'), findsOneWidget));

  final browser = <dynamic>[
    selectedBrowserSemesterCodeProvider.overrideWith((_) async => 'spring2027'),
    availableCoursesProvider.overrideWith((_) async => const [
          CourseMetadata(code: 'CSE302', name: 'Database Systems', creditVal: 3),
          CourseMetadata(code: 'ICE251', name: 'Signals and Systems', creditVal: 3),
        ]),
    userEnrollmentDetailsProvider.overrideWith((_) async => [
          {'course_code': 'CSE302', 'section': '2', 'section_id': 'b', 'timing': 'M 3:10 PM-4:40 PM'},
          {'course_code': 'GEN210', 'section': '1', 'section_id': 'z', 'timing': 'S 8:30 AM-10:00 AM'},
        ]),
    courseSectionsProvider(semesterCode: 'spring2027', courseCode: 'CSE302').overrideWith((_) async => const [
          CourseSection(id: 'a', code: 'CSE302', section: '1', capacity: '40/40', facultyInitials: 'TIS',
              sessions: [CourseSession(day: 'S', startTime: '8:30 AM', endTime: '10:00 AM')]),
          CourseSection(id: 'b', code: 'CSE302', section: '2', capacity: '36/40', facultyInitials: 'DMZ',
              sessions: [CourseSession(day: 'M', startTime: '3:10 PM', endTime: '4:40 PM')]),
        ]),
  ];
  screens('browser', () => const CourseBrowserScreen(), overrides: browser, then: (t) async {
    await t.ensureVisible(find.text('Database Systems'));
    await t.pumpAndSettle();
    await t.tap(find.text('Database Systems'));
    await t.pumpAndSettle();
    expect(find.text('Clashes with GEN210', skipOffstage: false), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded, skipOffstage: false), findsOneWidget);
  });
  testWidgets('removing a course asks first', (t) async {
    await pumpPhone(t, const CourseBrowserScreen(), overrides: browser);
    await t.tap(find.text('Database Systems'));
    await t.pumpAndSettle();
    await t.tap(find.text('Section 2, DMZ'));
    await t.pumpAndSettle();
    expect(find.text('Remove CSE302?'), findsOneWidget);
    expect(find.textContaining('Your registration at the university does not change'), findsOneWidget);
  });
}
