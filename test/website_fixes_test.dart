import 'dart:convert';

import 'package:ewumate/core/data/sync/scope_catalog.dart';
import 'package:ewumate/core/models/faculty.dart';
import 'package:ewumate/core/services/saved_password_cleanup.dart';
import 'package:ewumate/features/advising/advising_time.dart';
import 'package:ewumate/features/advising/presentation/widgets/sniper/sniper_automation_tab.dart';
import 'package:ewumate/features/auth/auth_providers.dart';
import 'package:ewumate/features/faculty_directory/presentation/providers/faculty_providers.dart';
import 'package:ewumate/features/services/repositories/history_sync_plan.dart';
import 'package:ewumate/features/study_vault/data/material_kinds.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/bundled_fonts.dart';

void main() {
  setUpAll(loadBundledFonts);

  group('advising time', () {
    final now = DateTime(2027, 4, 1, 12);

    test('is Bangladesh time in any time zone', () {
      expect(bdtNow(DateTime.utc(2027, 4, 1, 20)), DateTime(2027, 4, 2, 2));
      expect(bdtIso(DateTime(2027, 4, 12, 9, 30)), '2027-04-12T09:30:00+06:00');
      expect(readAdvisingStart('2027-04-12T09:30:00+06:00', now: now), DateTime(2027, 4, 12, 9, 30));
      expect(readAdvisingStart('2027-04-12T03:30:00+00:00', now: now), DateTime(2027, 4, 12, 9, 30));
    });

    test('a passed, missing or broken one is no time at all', () {
      for (final raw in ['2026-12-04T16:00:00+06:00', null, '', 'soon']) {
        expect(readAdvisingStart(raw, now: now), isNull, reason: '$raw');
      }
    });

    testWidgets('the page says so until a time is set, and offers to set one with the switch off', (t) async {
      var picks = 0;
      Widget tab(DateTime? start) => MaterialApp(
            home: Scaffold(
              body: SniperAutomationTab(
                jobState: 'SAVED', autoAdvisingOptIn: false, countdownString: 'No advising time set',
                advisingStartTime: start, combosCount: 1, isSavingToCloud: false, enrolledResults: const {},
                courseResults: const {}, consoleLogs: const [], onToggleAutoOptIn: (_) {},
                onPickDateTime: () => picks++, onViewCombos: () {}, onSaveToDb: () {}, onStartManual: () {},
                onCancel: () {},
              ),
            ),
          );
      await t.pumpWidget(tab(null));
      expect(find.text('No advising time set'), findsOneWidget);
      await t.tap(find.text('Set time'));
      expect(picks, 1);
      await t.pumpWidget(tab(DateTime(2027, 4, 12, 9, 30)));
      expect(find.text('Mon 12 Apr 2027, 9:30 AM, Bangladesh time'), findsOneWidget);
      expect(find.text('Change'), findsOneWidget);
    });
  });

  group('saved portal passwords', () {
    test('are removed, and the plan stays', () async {
      SharedPreferences.setMockInitialValues({
        'portal_local_saved_password': 'secret',
        'portal_local_saved_id': 'id',
        'portal_remember_credentials': true,
        advisingPlanKey: jsonEncode({'student_id': 'id', 'password': 'secret', 'course_preferences': {'CSE101': []}}),
        'theme': 'dark',
      });
      await removeSavedPortalPasswords();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {advisingPlanKey, 'theme'});
      expect(jsonDecode(prefs.getString(advisingPlanKey)!), {'student_id': 'id', 'course_preferences': {'CSE101': []}});
    });

    test('an unreadable plan goes, and an empty browser is fine', () async {
      SharedPreferences.setMockInitialValues({advisingPlanKey: '{"password":"sec'});
      await removeSavedPortalPasswords();
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      await removeSavedPortalPasswords();
    });
  });

  group('Portal Sync', () {
    Map<String, dynamic> row(int id, String course, String sem) => {'id': id, 'course_code': course, 'semester_code': sem};
    Map<String, dynamic> grade(String course, String sem, [String g = 'A']) =>
        {'course_code': course, 'semester_code': sem, 'grade': g, 'grade_point': 3.75, 'credits': 3};

    test('updates a saved course in place, whatever its spelling', () {
      final plan = planHistorySync(
        userId: 'u',
        existing: [row(1, 'CSE 101', 'Fall 2025'), row(2, 'CSE101', 'fall2025')],
        sheet: [grade('CSE101', 'fall2025'), grade('MAT101', 'Fall 2025', 'B')],
      );
      expect(plan.save.map((r) => (r['course_code'], r['semester_code'], r['grade'])),
          [('CSE 101', 'Fall 2025', 'A'), ('MAT101', 'fall2025', 'B')]);
      expect(plan.removeIds, [2]);
    });

    test('removes only what an older, complete semester no longer has', () {
      final plan = planHistorySync(
        userId: 'u',
        existing: [
          row(1, 'ENG101', 'spring2026'), // gone from an older semester on the sheet
          row(2, 'CSE205', 'summer2026'), // newest on the sheet: not all published yet
          row(3, 'CSE301', 'fall2026'), // not on the sheet yet
          row(4, 'GEN201', 'fall2025'), // a semester the sheet does not have
        ],
        sheet: [grade('CSE103', 'spring2026'), grade('CSE207', 'summer2026')],
      );
      expect(plan.removeIds, [1]);
    });

    test('an empty sheet changes nothing, and a repeated course is saved once', () {
      expect(planHistorySync(userId: 'u', existing: [row(1, 'CSE101', 'fall2025')], sheet: const []).removeIds, isEmpty);
      final plan = planHistorySync(
          userId: 'u', existing: const [], sheet: [grade('CSE101', 'fall2025', 'F'), grade('CSE 101', 'Fall 2025', 'B')]);
      expect(plan.save.single['grade'], 'B');
    });
  });

  group('grade prompt', () {
    final active = {
      'track': 'tri_semester',
      'current_semester_code': 'spring2027',
      'grade_submission_deadline': '2027-04-26',
    };
    List<Object?> asked(List<Map<String, dynamic>> enrollments, [List<Map<String, dynamic>> done = const []]) => [
          for (final e in enrollmentsNeedingGrades(
            track: 'tri_semester', active: active, enrollments: enrollments, completedCourses: done, now: DateTime(2027, 1, 20),
          ))
            e['course_code'],
        ];
    Map<String, dynamic> e(String code, String sem, String status) =>
        {'course_code': code, 'semester_code': sem, 'status': status, 'grade': null};

    test('asks for the semester that just ended, also when the switch marked it completed', () {
      expect(asked([e('CSE101', 'fall2026', 'completed'), e('CSE103', 'Fall 2026', 'enrolled')]), ['CSE101', 'CSE103']);
    });

    test('leaves older completed, running, and already graded courses alone', () {
      expect(asked([e('A1', 'summer2026', 'completed'), e('B1', 'spring2027', 'enrolled')]), isEmpty);
      expect(asked([e('CSE 101', 'Fall 2026', 'enrolled')], [{'course_code': 'CSE101', 'semester_code': 'fall2026'}]), isEmpty);
    });

    test('the semester before, for both tracks', () {
      expect(previousSemester('spring2027'), 'fall2026');
      expect(previousSemester('Fall 2026'), 'summer2026');
      expect(previousSemester('fall2026', biSemester: true), 'spring2026');
      expect(previousSemester('later'), isNull);
    });
  });

  group('filters', () {
    test('departments are the ones teachers are listed under', () {
      Faculty f(String dept) => Faculty.fromMap({'department': dept, 'department_name': 'Department of $dept'});
      final list = facultyDepartments([f('BBA'), f('MDS'), f('MDS')]);
      expect(list, ['All', 'MDS', 'BBA']);
    });

    test('mid questions include both names they are stored under', () {
      expect(materialKinds['Mid questions'], containsAll(['Mid Question', 'Mid Questions']));
      expect(materialKindName('Mid Question'), 'Mid questions');
    });

    test('my uploads are filtered by their real subjects', () {
      expect(courseSubjects(['MAT 101', 'cse103', 'MAT205', null]), ['All', 'CSE', 'MAT']);
      expect(courseSubject('BUS231'), 'BUS');
    });
  });
}
