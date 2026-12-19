import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:ewumate/core/data/data_providers.dart';
import 'package:ewumate/core/data/db/app_database.dart';
import 'package:ewumate/core/data/sync/scope_catalog.dart';
import 'package:ewumate/core/models/profile.dart';
import 'package:ewumate/core/providers/academic_providers.dart';
import 'package:ewumate/core/providers/supabase_provider.dart';
import 'package:ewumate/core/repositories/auth_repository.dart';
import 'package:ewumate/core/repositories/profile_repository.dart';
import 'package:ewumate/features/services/presentation/cover_members_card.dart';
import 'package:ewumate/features/services/presentation/cover_page_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/bundled_fonts.dart';

/// A local database whose program list has already synced.
Future<AppDatabase> _database() async {
  final db = AppDatabase(NativeDatabase.memory());
  final scope = ScopeCatalog.scopeOf('programs')!;
  await db.into(db.syncScopes).insert(SyncScopesCompanion.insert(scope: scope, cursor: const Value('c1')));
  for (final p in const [
    {'program_code': 'CSE', 'name': 'B.Sc. in CSE', 'department_name': 'Computer Science'},
    {'program_code': 'EEE', 'name': 'B.Sc. in EEE', 'department_name': 'Electrical Engineering'},
  ]) {
    await db.putRow(tbl: 'programs', rowId: p['program_code']!, scope: scope, data: p);
  }
  for (final s in ['user:u1', 'courses:fall2026']) {
    await db.into(db.syncScopes).insert(SyncScopesCompanion.insert(scope: s, cursor: const Value('c1')));
  }
  for (final c in const [
    {'course_code': 'CSE207', 'section_number': '1', 'course_name': 'Data Structures', 'faculty_full_name': 'Teacher A'},
    {'course_code': 'CSE110', 'section_number': '1', 'faculty_full_name': 'Teacher B'},
  ]) {
    final code = c['course_code']!;
    await db.putRow(tbl: 'courses_fall2026', rowId: code, scope: 'courses:fall2026', semester: 'fall2026', data: c);
    await db.putRow(
        tbl: 'enrollments',
        rowId: code,
        scope: 'user:u1',
        semester: 'fall2026',
        data: {'user_id': 'u1', 'course_code': code, 'section': '1', 'semester_code': 'fall2026'});
  }
  // The course list (course_metadata) has not synced, so reading it fails here.
  return db;
}

Future<void> _pump(WidgetTester tester, {String? semester}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = (await tester.runAsync(_database))!;
  addTearDown(db.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        supabaseClientProvider.overrideWithValue(SupabaseClient('http://localhost', 'test',
            authOptions: const AuthClientOptions(autoRefreshToken: false))),
        currentUserProvider.overrideWithValue(
            const User(id: 'u1', appMetadata: {}, userMetadata: {}, aud: '', createdAt: '')),
        userProfileProvider.overrideWith((ref) => Stream.value(
            const Profile(id: 'u1', fullName: 'Lead Student', studentId: '1', programCode: 'CSE'))),
        currentSemesterCodeProvider.overrideWith((ref) async => semester),
        academicStateProvider.overrideWith((ref) async => null),
        semestersProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(theme: ThemeData.dark(), home: const CoverPageScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _field(String label, [int index = 0]) =>
    find.widgetWithText(TextFormField, label, skipOffstage: false).at(index);

Future<void> _show(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await _show(tester, field);
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _pickTemplate(WidgetTester tester, String label) async {
  await tester.tap(find.text('Assignment'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// Presses Generate and returns what was sent, or null when the form stopped it.
Future<Map<String, dynamic>?> _generate(WidgetTester tester) async {
  Map<String, dynamic>? sent;
  await _show(tester, find.text('Generate PDF Cover Page'));
  await http.runWithClient(() async {
    await tester.tap(find.text('Generate PDF Cover Page'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('raw server text'), findsNothing);
  }, () => MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{"error": "raw server text"}', 500);
      }));
  // Let the message bar over the button go away.
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  return sent;
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('a title typed at the top is sent after scrolling to the button', (tester) async {
    await _pump(tester);
    await _type(tester, _field('Topic / Project Title'), 'My title');
    await _type(tester, _field('Course Code'), 'CSE207');

    final sent = await _generate(tester);
    expect(sent?['topic'], 'My title');
    expect(sent?['students'], hasLength(1));
  });

  testWidgets('a group assignment takes 2 to 6 students', (tester) async {
    await _pump(tester);
    await _pickTemplate(tester, 'Group Assignment');
    await _type(tester, _field('Course Code'), 'CSE207');
    expect(find.text('2 of 6', skipOffstage: false), findsOneWidget);
    expect(await _generate(tester), isNull, reason: 'the second member is blank');

    for (var i = 0; i < 4; i++) {
      await _show(tester, find.text('Add member', skipOffstage: false));
      await tester.tap(find.text('Add member'));
      await tester.pumpAndSettle();
    }
    expect(find.text('6 of 6', skipOffstage: false), findsOneWidget);
    expect(find.text('Add member', skipOffstage: false), findsNothing);

    // The first "Full Name" and "Student ID" belong to the lead.
    for (var i = 1; i <= 5; i++) {
      await _type(tester, _field('Full Name', i), 'Member $i');
      await _type(tester, _field('Student ID', i), '10$i');
    }
    final six = await _generate(tester);
    expect([for (final s in six!['students'] as List) s['name']],
        ['Lead Student', 'Member 1', 'Member 2', 'Member 3', 'Member 4', 'Member 5']);
    expect((six['students'] as List).last['program'], 'B.Sc. in CSE');

    // Removing one from the middle keeps everyone else's text.
    final remove = find.byTooltip('Remove member 3');
    await _show(tester, remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.text('Member 1', skipOffstage: false), findsOneWidget);
    final five = await _generate(tester);
    expect([for (final s in five!['students'] as List) s['id']], ['1', '101', '103', '104', '105']);
  });

  testWidgets('letters the PDF cannot print are refused', (tester) async {
    await _pump(tester);
    await _type(tester, _field('Course Code'), 'CSE207');
    await _type(tester, _field('Topic / Project Title'), '\u0986\u09ae\u09bf');
    expect(await _generate(tester), isNull);
    expect(find.text('Use English letters', skipOffstage: false), findsOneWidget);
  });

  testWidgets("picking another course never keeps the last one's details", (tester) async {
    await _pump(tester, semester: 'fall2026');
    Future<void> pick(String code) async {
      await _show(tester, find.byIcon(Icons.arrow_drop_down_circle_outlined, skipOffstage: false));
      await tester.tap(find.byIcon(Icons.arrow_drop_down_circle_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('$code (Sec 1)'));
      await tester.pumpAndSettle();
    }

    await pick('CSE207');
    expect(find.text('Data Structures', skipOffstage: false), findsOneWidget);
    expect(find.text('Teacher A', skipOffstage: false), findsOneWidget);

    // This one has a teacher but no title, and looking the title up fails.
    await pick('CSE110');
    final sent = await _generate(tester);
    expect(sent?['course_code'], 'CSE110');
    expect(sent?['course_title'], '');
    expect(sent?['teacher_name'], 'Teacher B');
  });

  test('control characters are refused, pasted tabs are not', () {
    expect(coverText('A\u0007B'), 'Use English letters');
    expect(coverText('A\tB'), isNull);
  });
}
