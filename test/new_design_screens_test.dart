import 'dart:io';
import 'dart:ui' as ui;

import 'package:ewumate/core/constants/onboarding_steps.dart';
import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/sync/sync_status.dart';
import 'package:ewumate/core/models/course_metadata.dart';
import 'package:ewumate/core/models/task.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/repositories/course_repository.dart';
import 'package:ewumate/core/repositories/task_repository.dart';
import 'package:ewumate/core/theme/app_theme.dart';
import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/ewumate_app_bar.dart';
import 'package:ewumate/core/widgets/glass_kit.dart';
import 'package:ewumate/features/dashboard/dashboard_logic.dart';
import 'package:ewumate/features/schedule/presentation/widgets/pending_events_tab.dart';
import 'package:ewumate/features/schedule/presentation/widgets/schedule_upcoming_tab.dart';
import 'package:ewumate/features/semester_progress/semester_options.dart';
import 'package:ewumate/features/semester_progress/semester_progress_repository.dart';
import 'package:ewumate/features/semester_progress/semester_progress_screen.dart';
import 'package:ewumate/features/tasks/presentation/tasks_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _dumpDir = Platform.environment['DUMP_PREVIEWS_DIR'];

Future<void> _loadTestFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<void> loadFamily(String family, String filePath) async {
    final file = File(filePath);
    if (!file.existsSync()) return;
    final bytes = await file.readAsBytes();
    final loader = FontLoader(family)..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }

  for (final name in [
    'Sora_regular',
    'Sora_500',
    'Sora_600',
    'Sora_700',
    'Sora_800',
    'Sora',
  ]) {
    final path = name.contains('700') || name.contains('800')
        ? 'assets/fonts/Sora-Bold.ttf'
        : name.contains('600')
            ? 'assets/fonts/Sora-SemiBold.ttf'
            : 'assets/fonts/Sora-Regular.ttf';
    await loadFamily(name, path);
  }

  const fallback = r'C:\Windows\Fonts\segoeui.ttf';
  const fallbackBold = r'C:\Windows\Fonts\segoeuib.ttf';
  final bodyFont = File(fallback).existsSync() ? fallback : 'assets/fonts/Sora-Regular.ttf';
  final boldFont = File(fallbackBold).existsSync() ? fallbackBold : 'assets/fonts/Sora-Bold.ttf';

  for (final name in [
    'Inter',
    'Inter_regular',
    'Inter_400',
    'Inter_500',
    'Inter_600',
    'Inter_700',
    'Inter_800',
  ]) {
    await loadFamily(name, name.contains('600') || name.contains('700') || name.contains('800') ? boldFont : bodyFont);
  }
}

User _fakeUser() => const User(
      id: 'test-user-id',
      appMetadata: {},
      userMetadata: {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    );

List<Task> _sampleTasks() {
  final now = DateTime.now();
  return [
    Task(
      id: 't1',
      userId: 'test-user-id',
      title: 'Quiz 1',
      courseCode: 'MAT205',
      type: 'quiz',
      dueDate: now.add(const Duration(days: 1, hours: 2)),
    ),
    Task(
      id: 't2',
      userId: 'test-user-id',
      title: 'Lab report 3',
      courseCode: 'ICE217',
      type: 'lab',
      dueDate: now.add(const Duration(days: 2, hours: 4)),
    ),
    Task(
      id: 't3',
      userId: 'test-user-id',
      title: 'Essay outline on postcolonial literature',
      courseCode: 'ENG102',
      type: 'assignment',
      dueDate: now.add(const Duration(days: 12)),
    ),
    Task(
      id: 't4',
      userId: 'test-user-id',
      title: 'Mid exam',
      courseCode: 'ICE245',
      type: 'exam',
      dueDate: now.add(const Duration(days: 16)),
    ),
    Task(
      id: 't5',
      userId: 'test-user-id',
      title: 'Algorithm analysis worksheet',
      courseCode: 'ICE245',
      type: 'assignment',
      dueDate: now.subtract(const Duration(days: 2)),
    ),
    Task(
      id: 't6',
      userId: 'test-user-id',
      title: 'Lab 1 setup',
      courseCode: 'ICE217',
      type: 'lab',
      dueDate: now.subtract(const Duration(days: 5)),
      isCompleted: true,
    ),
  ];
}

List<Map<String, dynamic>> _sampleCourses() => [
      {
        'id': 'c1',
        'user_id': 'test-user-id',
        'semester_code': 'Spring2027',
        'course_code': 'ICE217',
        'dist_mid': 30.0,
        'dist_quiz': 12.0,
        'dist_final': 40.0,
        'obt_mid': 24.5,
        'obt_quizzes': [5.0, 5.0],
        'marks_data': {
          'attendance': {
            'dates': {'2026-12-01': 'joined', '2026-12-03': 'joined', '2026-12-08': 'joined', '2026-12-10': 'missed'},
            'types': {},
          },
        },
      },
      {
        'id': 'c2',
        'user_id': 'test-user-id',
        'semester_code': 'Spring2027',
        'course_code': 'ICE245',
        'dist_mid': 30.0,
        'dist_quiz': 17.0,
        'dist_final': 40.0,
        'obt_mid': 26.4,
        'obt_quizzes': [7.5, 7.5],
        'marks_data': {
          'attendance': {
            'dates': {'2026-12-01': 'joined', '2026-12-03': 'joined', '2026-12-08': 'joined', '2026-12-10': 'joined'},
            'types': {},
          },
        },
      },
      {
        'id': 'c3',
        'user_id': 'test-user-id',
        'semester_code': 'Spring2027',
        'course_code': 'ENG102',
        'dist_mid': 30.0,
        'dist_final': 40.0,
        'obt_mid': 27.0,
        'marks_data': {
          'attendance': {'dates': {}, 'types': {}},
        },
      },
      {
        'id': 'c4',
        'user_id': 'test-user-id',
        'semester_code': 'Spring2027',
        'course_code': 'GEN226',
        'dist_mid': 24.0,
        'dist_final': 40.0,
        'obt_mid': 20.4,
        'marks_data': {
          'attendance': {'dates': {'2026-12-02': 'joined', '2026-12-04': 'joined'}, 'types': {}},
        },
      },
      {
        'id': 'c5',
        'user_id': 'test-user-id',
        'semester_code': 'Spring2027',
        'course_code': 'MAT205',
        'dist_mid': 30.0,
        'dist_quiz': 15.0,
        'dist_final': 40.0,
        'obt_mid': 17.0,
        'obt_quizzes': [4.5, 4.5],
        'marks_data': {
          'attendance': {
            'dates': {'2026-12-01': 'joined', '2026-12-03': 'missed', '2026-12-08': 'missed'},
            'types': {},
          },
        },
      },
      {
        'id': 'c6',
        'user_id': 'test-user-id',
        'semester_code': 'Spring2027',
        'course_code': 'CSE302',
        'dist_mid': 30.0,
        'dist_final': 40.0,
        'marks_data': {
          'attendance': {'dates': {}, 'types': {}},
        },
      },
    ];

List<CourseMetadata> _sampleMetadata() => const [
      CourseMetadata(code: 'ICE217', name: 'Digital Electronics', creditVal: 4),
      CourseMetadata(code: 'ICE245', name: 'Algorithms', creditVal: 4),
      CourseMetadata(code: 'ENG102', name: 'Composition and Communication Skills', creditVal: 3),
      CourseMetadata(code: 'GEN226', name: 'Emergence of Bangladesh', creditVal: 3),
      CourseMetadata(code: 'MAT205', name: 'Linear Algebra', creditVal: 3),
      CourseMetadata(code: 'CSE302', name: 'Database Systems', creditVal: 4.5),
    ];

List<Map<String, dynamic>> _sampleTwoWeekSchedule() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final dayAfter = today.add(const Duration(days: 2));

  return [
    {
      'date': today,
      'dateStr': '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}',
      'isHoliday': false,
      'events': const <Map<String, dynamic>>[],
      'classes': [
        ScheduleItem(
          id: 's1',
          courseCode: 'ICE217',
          courseName: 'Digital Electronics',
          sessionType: 'Lab',
          day: 'Monday',
          startTime: '10:10 AM',
          endTime: '12:10 PM',
          room: '534',
          faculty: 'ARN',
        ),
        ScheduleItem(
          id: 's2',
          courseCode: 'MAT205',
          courseName: 'Linear Algebra',
          sessionType: 'Theory',
          day: 'Monday',
          startTime: '1:30 PM',
          endTime: '3:00 PM',
          room: '218',
          faculty: 'MHR',
        ),
        ScheduleItem(
          id: 's3',
          courseCode: 'ICE245',
          courseName: 'Algorithms',
          sessionType: 'Theory',
          day: 'Monday',
          startTime: '3:10 PM',
          endTime: '4:40 PM',
          room: '108',
          faculty: 'SRA',
        ),
      ],
    },
    {
      'date': tomorrow,
      'dateStr': '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}',
      'isHoliday': false,
      'events': const <Map<String, dynamic>>[],
      'classes': [
        ScheduleItem(
          id: 's4',
          courseCode: 'ENG102',
          courseName: 'English Composition',
          sessionType: 'Theory',
          day: 'Tuesday',
          startTime: '10:10 AM',
          endTime: '11:40 AM',
          room: '302',
          faculty: 'FAR',
        ),
      ],
    },
    {
      'date': dayAfter,
      'dateStr': '${dayAfter.year}-${dayAfter.month.toString().padLeft(2, '0')}-${dayAfter.day.toString().padLeft(2, '0')}',
      'isHoliday': true,
      'holidayReason': 'Victory Day',
      'events': const <Map<String, dynamic>>[],
      'classes': const <ScheduleItem>[],
    },
  ];
}

Future<void> _capture(WidgetTester tester, String fileName) async {
  if (_dumpDir == null || _dumpDir!.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('capture_root')));
  final image = boundary.toImageSync(pixelRatio: 2.0);
  await tester.runAsync(() async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      final dir = Directory(_dumpDir!);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      await File('${dir.path}${Platform.pathSeparator}$fileName').writeAsBytes(byteData.buffer.asUint8List());
    }
    image.dispose();
  });
}

class _IdleSyncStatus extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus();
}

Future<void> _pumpFramed(
  WidgetTester tester, {
  required Widget child,
  required bool dark,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  List<dynamic> overrides = const [],
}) async {
  EwuColors.current = dark ? EwuColors.dark : EwuColors.light;
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = size * 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => child),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        syncStatusProvider.overrideWith(_IdleSyncStatus.new),
        ...overrides.cast(),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, widget) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: RepaintBoundary(key: const Key('capture_root'), child: widget!),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadTestFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'tutorial_${OnboardingSteps.tasksKey}': true,
      'tutorial_${OnboardingSteps.semesterProgressKey}': true,
      'tutorial_${OnboardingSteps.scheduleKey}': true,
    });
  });

  group('TasksScreen renders cleanly', () {
    for (final dark in [false, true]) {
      testWidgets('Tasks ${dark ? "dark" : "light"}', (tester) async {
        await _pumpFramed(
          tester,
          dark: dark,
          child: const TasksScreen(),
          overrides: [
            currentUserProvider.overrideWith((_) => _fakeUser()),
            allTasksStreamProvider.overrideWith((_) => Stream.value(_sampleTasks())),
          ],
        );
        expect(find.text('Quiz 1'), findsOneWidget);
        expect(find.text('Lab report 3'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _capture(tester, 'tasks_${dark ? "dark" : "light"}.png');
      });
    }

    testWidgets('Tasks small phone + 1.35x text scale has no overflow', (tester) async {
      await _pumpFramed(
        tester,
        dark: false,
        size: const Size(360, 780),
        textScale: 1.35,
        child: const TasksScreen(),
        overrides: [
          currentUserProvider.overrideWith((_) => _fakeUser()),
          allTasksStreamProvider.overrideWith((_) => Stream.value(_sampleTasks())),
        ],
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('SemesterProgressScreen renders cleanly', () {
    for (final dark in [false, true]) {
      testWidgets('Progress ${dark ? "dark" : "light"}', (tester) async {
        await _pumpFramed(
          tester,
          dark: dark,
          child: const SemesterProgressScreen(),
          overrides: [
            currentUserProvider.overrideWith((_) => _fakeUser()),
            currentSemesterCodeProvider.overrideWith((_) async => 'Spring2027'),
            studentSemestersProvider.overrideWith((_) async => ['Spring2027', 'Fall2026']),
            allCoursesProvider.overrideWith((_) async => _sampleMetadata()),
            semesterProgressDataProvider('Spring2027').overrideWith((_) => Stream.value(_sampleCourses())),
          ],
        );
        expect(find.text('ICE217'), findsOneWidget);
        expect(find.text('82%'), findsOneWidget);
        expect(find.text('MAT205'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _capture(tester, 'progress_${dark ? "dark" : "light"}.png');
      });
    }

    testWidgets('Progress small phone + 1.35x text scale has no overflow', (tester) async {
      await _pumpFramed(
        tester,
        dark: false,
        size: const Size(360, 780),
        textScale: 1.35,
        child: const SemesterProgressScreen(),
        overrides: [
          currentUserProvider.overrideWith((_) => _fakeUser()),
          currentSemesterCodeProvider.overrideWith((_) async => 'Spring2027'),
          studentSemestersProvider.overrideWith((_) async => ['Spring2027', 'Fall2026']),
          allCoursesProvider.overrideWith((_) async => _sampleMetadata()),
          semesterProgressDataProvider('Spring2027').overrideWith((_) => Stream.value(_sampleCourses())),
        ],
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Schedule tabs render cleanly', () {
    Widget buildScheduleFrame() => DefaultTabController(
          length: 3,
          child: Builder(
            builder: (context) {
              final colors = context.ewuColors;
              return FullGradientScaffold(
                appBar: EWUmateAppBar(
                  title: 'Manage Schedule',
                  actions: [
                    IconButton(
                      tooltip: 'Add Class',
                      icon: Icon(Icons.add_rounded, color: colors.accent),
                      onPressed: () {},
                    ),
                    IconButton(
                      tooltip: 'Sync Routine from Portal',
                      icon: Icon(Icons.cloud_sync_rounded, color: colors.accent),
                      onPressed: () {},
                    ),
                  ],
                  bottom: TabBar(
                    indicatorColor: colors.accent,
                    indicatorWeight: 3,
                    labelColor: colors.accent,
                    unselectedLabelColor: colors.textSecondary,
                    tabs: const [
                      Tab(text: 'Upcoming'),
                      Tab(text: 'Past 7 Days'),
                      Tab(text: 'Pending Events'),
                    ],
                  ),
                ),
                body: TabBarView(
                  children: [
                    ScheduleUpcomingTab(
                      semCode: 'Spring2027',
                      allTasks: _sampleTasks(),
                      twoWeekSchedule: _sampleTwoWeekSchedule(),
                      onSyncRoutine: () {},
                      onDeleteClass: (_, __) {},
                      onCancelClass: (_, __) {},
                    ),
                    const SizedBox.shrink(),
                    PendingEventsTab(
                      pendingActions: const [
                        {'course_code': 'ICE217', 'date': '2026-12-20'},
                      ],
                      onRevert: (_) {},
                      onMakeup: (_) {},
                    ),
                  ],
                ),
              );
            },
          ),
        );

    for (final dark in [false, true]) {
      testWidgets('Schedule ${dark ? "dark" : "light"}', (tester) async {
        await _pumpFramed(tester, dark: dark, child: buildScheduleFrame());
        expect(find.text('Digital Electronics'), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _capture(tester, 'schedule_${dark ? "dark" : "light"}.png');
      });
    }

    testWidgets('Schedule small phone + 1.35x text scale has no overflow', (tester) async {
      await _pumpFramed(
        tester,
        dark: false,
        size: const Size(360, 780),
        textScale: 1.35,
        child: buildScheduleFrame(),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
