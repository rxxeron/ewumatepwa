import 'package:ewumate/core/models/academic_state.dart';
import 'package:ewumate/core/models/course_section.dart';
import 'package:ewumate/core/models/faculty.dart';
import 'package:ewumate/core/models/faculty_office_hour.dart';
import 'package:ewumate/core/models/faculty_review.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/providers/academic_providers.dart' as academic;
import 'package:ewumate/core/providers/supabase_provider.dart';
import 'package:ewumate/core/repositories/academic_data_repository.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/repositories/faculty_repository.dart';
import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/core/widgets/onboarding_overlay.dart';
import 'package:ewumate/core/widgets/primitives/ewu_picker.dart';
import 'package:ewumate/features/faculty_directory/presentation/faculty_details_screen.dart';
import 'package:ewumate/features/faculty_directory/presentation/faculty_directory_screen.dart';
import 'package:ewumate/features/faculty_directory/presentation/faculty_list_screen.dart';
import 'package:ewumate/features/faculty_directory/presentation/providers/faculty_providers.dart';
import 'package:ewumate/features/faculty_directory/presentation/widgets/details/faculty_reviews_tab.dart';
import 'package:ewumate/features/services/data/faculty_assignment_repository.dart';
import 'package:ewumate/features/services/presentation/cover_page_screen.dart';
import 'package:ewumate/features/services/presentation/faculty_assignment/my_faculty_reports_screen.dart';
import 'package:ewumate/features/services/presentation/faculty_assignment_screen.dart';
import 'package:ewumate/features/study_vault/data/material_kinds.dart';
import 'package:ewumate/features/study_vault/data/models/study_material.dart';
import 'package:ewumate/features/study_vault/presentation/my_study_materials_screen.dart';
import 'package:ewumate/features/study_vault/presentation/providers/study_vault_providers.dart';
import 'package:ewumate/features/study_vault/presentation/study_vault_screen.dart';
import 'package:ewumate/features/study_vault/presentation/upload_study_material_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

Faculty teacher(String initials, String name, String dept) => Faculty(
    id: initials, shortName: initials, fullName: name, designation: 'Associate Professor', departmentName: dept,
    email: '${initials.toLowerCase()}@example.edu', officeRoom: '617');

final people = [
  teacher('ARN', 'Dr. A. Rahman', 'CSE'),
  teacher('DMZ', 'D. M. Zaman', 'CSE'),
  teacher('FHQ', 'Farah Haque', 'ENG'),
  teacher('SKD', 'S. Karim Dey', 'MDS'),
];

FacultyReview review(String id, double score, {String status = 'approved', String? tips, String? note, String? why}) =>
    FacultyReview(
      id: id, userId: 'u', facultyInitials: 'ARN', courseCode: 'ICE217', semester: 'Fall 2026', status: status,
      clarityRating: score, gradingFairness: score - 0.3, examAlignment: score, officeHoursAccessibility: score,
      attendanceStrictness: 4, examPrepTips: tips, reviewNote: note, adminRejectionNote: why,
      createdAt: DateTime(2026, 12), updatedAt: DateTime(2026, 12));

class _Assign implements FacultyAssignmentRepository {
  @override
  Future<List<Map<String, dynamic>>> fetchFacultyMasterList() async => [
        for (final p in people) {'short_name': p.shortName, 'full_name': p.fullName, 'designation_name': 'Lecturer'},
      ];
  @override
  Future<List<String>> recentSemesters() async => ['Spring2027', 'Fall2026'];
  @override
  Future<({List<Map<String, dynamic>> enrolled, Map<String, List<String>> sections})> semesterCourses(String s) async => (
        enrolled: [
          {'course_code': 'ICE217', 'section': '4'},
          {'course_code': 'MAT205', 'section': '3'},
        ],
        sections: {
          'ICE217': ['1', '2', '3', '4'],
          'MAT205': ['1', '2', '3'],
        },
      );
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Academic implements AcademicDataRepository {
  @override
  Future<List<Map<String, dynamic>>> programs() async => [
        {'program_code': 'ICE', 'name': 'B.Sc. in ICE', 'department_name': 'Computer Science and Engineering'},
      ];
  @override
  Future<List<Map<String, dynamic>>> myEnrollments({String? semesterCode}) async => [
        {'course_code': 'ICE245', 'section': '2'},
      ];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

FacultyAssignmentSubmission report(String id, String code, String section, String initials, String status, {String? note}) =>
    FacultyAssignmentSubmission(
      id: id, userId: 'u', submissionType: 'MULTI', semester: 'Spring2027', screenshotUrl: '', status: status, adminNotes: note,
      createdAt: DateTime(2026, 11, 10),
      assignments: [FacultyAssignmentItem(courseCode: code, sectionNumber: section, facultyInitial: initials)],
    );

StudyMaterial file(String id, String name, String code, String kind, {String status = 'approved'}) => StudyMaterial(
      id: id, uploaderId: 'u', driveFileId: 'x', fileName: name, fileSizeBytes: 2516582, createdAt: DateTime(2026, 12),
      courseCode: code, facultyInitial: 'DMZ', fileType: kind, status: status);

void main() {
  setUpAll(loadBundledFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({'tutorial_screen_study_vault': true, 'tutorial_study_vault': true});
    OnboardingOverlay.resetSession();
  });

  final now = <dynamic>[
    academic.currentSemesterCodeProvider.overrideWith((_) async => 'Spring2027'),
    academic.academicStateProvider.overrideWith((_) async =>
        const AcademicState(track: 'tri_semester', currentSemesterCode: 'Spring2027', nextSemesterCode: 'Summer2027')),
  ];
  final directory = <dynamic>[
    allFacultyProvider.overrideWith((_) async => people),
    facultyRatingsProvider.overrideWith((_) async => {'ARN': (average: 4.6, count: 12), 'DMZ': (average: 4.4, count: 1)}),
  ];

  test('departments come from the people in them', () {
    expect(facultyDepartments(people), ['All', 'CSE', 'ENG', 'MDS']);
    expect(filterFaculty(people, 'zaman', 'All').single.shortName, 'DMZ');
    expect(filterFaculty(people, 'zaman', 'ENG'), isEmpty);
    expect(filterFaculty(people, '', 'MDS').single.shortName, 'SKD');
  });

  test('a kind of file finds every name it is stored under', () {
    expect(materialKinds['Mid questions'], containsAll(['Mid Question', 'Mid Questions']));
    expect(materialKindName('Mid Question'), 'Mid questions');
    expect(materialKindName('Project'), 'Project');
    expect(materialKindName(null), 'Other');
  });

  test('the faculty list keeps one version a day, newest first', () {
    final v = facultyListVersions([
      {'semester': 'Spring2027', 'timestamp': '2026-12-06T10:00:00', 'url': 'old'},
      {'semester': 'Spring2027', 'timestamp': '2026-12-08T09:00:00', 'url': 'morning'},
      {'semester': 'Spring2027', 'timestamp': '2026-12-08T17:00:00', 'url': 'evening'},
    ]);
    expect([for (final x in v) x.url], ['evening', 'old']);
    expect(v.first.semester, 'Spring 2027');
  });

  test('a picker finds words without their spaces and dots', () {
    const o = EwuOption('DMZ', 'D. M. Zaman', subtitle: 'DMZ', also: 'CSE 303');
    expect(o.matches('dm zaman'), isTrue);
    expect(o.matches('cse303'), isTrue);
    expect(o.matches('rahman'), isFalse);
  });

  screens('directory', () => const FacultyDirectoryScreen(), overrides: directory, then: (_) async {
    expect(find.text('4.6'), findsOneWidget);
    expect(find.text(' (12)'), findsOneWidget);
    expect(find.text('MDS'), findsOneWidget);
  });

  final details = [
    ...now,
    facultySectionsProvider(initials: 'ARN', semesterCode: 'Spring2027').overrideWith((_) async => const [
          CourseSection(id: '1', code: 'ICE217', courseName: 'Digital Electronics', section: '2', sessions: [
            CourseSession(day: 'Mon', startTime: '10:10', endTime: '12:10', room: '534'),
            CourseSession(day: 'Wed', startTime: '11:50', endTime: '1:20', room: '534'),
          ]),
          CourseSection(id: '2', code: 'ICE251', courseName: 'Signals and Systems', section: '2', sessions: [
            CourseSession(day: 'Mon', startTime: '8:30', endTime: '10:00', room: '412'),
            CourseSession(day: 'Wed', startTime: '8:30', endTime: '10:00', room: '412'),
          ]),
        ]),
    approvedOfficeHoursProvider.overrideWith((_, __) async => [
          for (final (d, a, b, f) in [('Tuesday', '11:00', '12:30', 'abc'), ('Sunday', '11:00', '12:30', 'unknown')])
            FacultyOfficeHour(id: d, facultyInitials: 'ARN', day: d, startTime: a, endTime: b, driveAccountId: '',
                driveFileId: f, fileName: '', status: 'approved', semesterCode: 'Spring2027', createdAt: DateTime(2026)),
        ]),
    facultyApprovedReviewsProvider.overrideWith((_, __) async => [
          review('a', 4.7, tips: 'Do every lab question again before the exam', note: 'Explains well and answers questions.'),
          review('b', 4.5),
        ]),
    facultyMyReviewsProvider.overrideWith(
        (_, __) async => [review('m', 4, status: 'rejected', why: 'Please leave out names of other students.')]),
  ];
  for (final (tab, seen, button) in [
    ('About', 'Initials', 'Copy Official Email'),
    ('Courses', 'Mon, Wed 8:30 to 10:00', 'Copy Official Email'),
    ('Hours', '11:00 to 12:30', 'Send new office hours'),
    ('Reviews', 'Sent back', 'Edit your review'),
    ('Contact', 'Email', 'Copy Official Email'),
  ]) {
    screens('teacher_${tab.toLowerCase()}', () => FacultyDetailsScreen(faculty: people.first), overrides: details,
        then: (t) async {
      await t.ensureVisible(find.widgetWithText(Tab, tab));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(Tab, tab));
      await t.pumpAndSettle();
      expect(find.text(seen, skipOffstage: false), findsWidgets);
      expect(find.text(button), findsOneWidget);
    });
  }
  testWidgets('a review opens to its details', (t) async {
    await pumpPhone(t, Scaffold(body: SingleChildScrollView(child: FacultyReviewCard(review('a', 4.7, tips: 'Practise')))));
    expect(find.text('Workload'), findsNothing);
    await t.tap(find.text('Practise'));
    await t.pumpAndSettle();
    expect(find.text('Manageable'), findsOneWidget);
    await capture(t, 'review_open');
  });

  final assign = <dynamic>[...now, facultyAssignmentRepositoryProvider.overrideWithValue(_Assign())];
  Future<void> addOne(WidgetTester t) async {
    await t.ensureVisible(find.text('Find the teacher'));
    await t.pumpAndSettle();
    await t.tap(find.text('Find the teacher'));
    await t.pumpAndSettle();
    await t.tap(find.text('D. M. Zaman'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Add to list'));
    await t.pumpAndSettle();
    await t.tap(find.text('Add to list'));
    await t.pumpAndSettle();
  }

  screens('assign', () => const FacultyAssignmentScreen(initialCourseCode: 'ICE217', initialSection: '4'), overrides: assign,
      then: (t) async {
    await addOne(t);
    expect(find.text('Section 4, theory', skipOffstage: false), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await t.pumpAndSettle();
  });
  screens('assign_proof', () => const FacultyAssignmentScreen(initialCourseCode: 'ICE217', initialSection: '4'),
      overrides: assign, then: (t) async {
    await addOne(t);
    await t.ensureVisible(find.text('Next: add proof'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next: add proof'));
    await t.pumpAndSettle();
    expect(find.text('Add a screenshot'), findsOneWidget);
  });
  testWidgets('another course starts with its theory class again', (t) async {
    await pumpPhone(t, const FacultyAssignmentScreen(initialCourseCode: 'ICE217', initialSection: '4'), overrides: assign);
    await addOne(t);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await t.pumpAndSettle();
    await t.tap(find.text('MAT205'));
    await t.pumpAndSettle();
    await addOne(t);
    expect(find.text('Section 3, theory', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('lab', skipOffstage: false), findsNothing);
  });
  screens('reports', () => const MyFacultyReportsScreen(), overrides: [
    myFacultyReportsProvider.overrideWith((_) async => [
          report('1', 'ICE217', '4', 'DMZ', 'PENDING'),
          report('2', 'MAT205', '3', 'SKD', 'APPROVED', note: 'Approved via Admin Panel'),
          report('3', 'GEN226', '7', 'MHR', 'REJECTED', note: 'the photo did not show the section number.'),
        ]),
  ], then: (_) async {
    expect(find.textContaining('did not show'), findsOneWidget);
    expect(find.textContaining('Admin Panel'), findsNothing);
  });

  screens('faculty_list', () => const FacultyListScreen(), overrides: [
    academic.facultySnapshotsProvider.overrideWith((_) async => [
          for (final d in ['2026-12-10', '2026-12-06', '2026-12-02'])
            {'semester': 'Spring2027', 'timestamp': '${d}T17:00:00', 'url': 'https://example.com/$d.pdf'},
        ]),
  ]);

  final files = [
    file('1', 'Mid questions, Fall 2026.pdf', 'ICE245', 'Mid Question'),
    file('2', 'Sorting, lecture 4.pptx', 'ICE245', 'Slide'),
    file('3', 'Quiz 2 with answers.jpg', 'MAT205', 'Quiz Questions'),
  ];
  screens('materials', () => const StudyVaultScreen(), overrides: [
    vaultFiltersProvider.overrideWith((_) => {'semester': 'fall2026'}),
    studyMaterialsProvider.overrideWith((_) async => files),
  ], then: (_) async => expect(find.text('Fall 2026'), findsOneWidget));
  screens('my_files', () => const MyStudyMaterialsScreen(), overrides: [
    mySharedCountProvider.overrideWith((_) async => 214),
    myStudyMaterialsProvider.overrideWith(
        (_) async => [...files, file('4', 'Essay sample.docx', 'ENG102', 'Other', status: 'pending')]),
  ], then: (_) async => expect(find.text('214 files shared'), findsOneWidget));
  screens('share_file', () => const UploadStudyMaterialScreen(), overrides: [
    ...now,
    semestersProvider.overrideWith((_) async => [
          {'value': 'spring2027', 'label': 'Spring 2027'},
          {'value': 'fall2026', 'label': 'Fall 2026'},
        ]),
    myCourseCodesProvider.overrideWith((_) async => ['ICE217', 'ICE245', 'MAT205', 'ENG102', 'GEN226']),
  ], then: (t) async {
    expect(find.text('Spring 2027', skipOffstage: false), findsWidgets);
    expect(find.text('Choose a file first', skipOffstage: false), findsOneWidget);
  });

  screens('cover', () => const CoverPageScreen(), overrides: [
    ...now,
    academicDataRepositoryProvider.overrideWithValue(_Academic()),
    supabaseClientProvider.overrideWith((_) =>
        SupabaseClient('http://localhost', 'test', authOptions: const AuthClientOptions(autoRefreshToken: false))),
    currentUserProvider
        .overrideWithValue(const User(id: 'u', appMetadata: {}, userMetadata: {}, aud: '', createdAt: '')),
    userProfileProvider.overrideWith((_) => Stream.value(
        const Profile(id: 'u', fullName: 'Nusrat Jahan', studentId: '2025-1-50-000', programCode: 'ICE'))),
    academic.semestersProvider.overrideWith((_) async => []),
  ]);
}
