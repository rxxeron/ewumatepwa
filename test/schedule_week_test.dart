import 'package:ewumate/core/theme/ewu_theme_extension.dart';
import 'package:ewumate/core/widgets/ewumate_app_bar.dart';
import 'package:ewumate/core/widgets/glass_kit.dart';
import 'package:ewumate/features/dashboard/dashboard_logic.dart';
import 'package:ewumate/features/schedule/presentation/widgets/schedule_week_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

ScheduleItem cls(String code, String name, String start, String end, String room, {bool cancelled = false}) => ScheduleItem(
    id: '$code$start', courseCode: code, courseName: name, sessionType: 'Theory', day: '', startTime: start, endTime: end,
    room: room, faculty: 'ARN', isCancelled: cancelled);

/// Monday 15 February 2027 is "today"; Sunday 21 is a holiday.
List<Map<String, dynamic>> week() => [
      for (var i = -7; i <= 14; i++)
        () {
          final d = DateTime(2027, 2, 15 + i);
          final off = d.day == 21 && d.month == 2;
          return {
            'date': d,
            'dateStr': DateFormat('yyyy-MM-dd').format(d),
            'isHoliday': off,
            'holidayReason': off ? 'Shaheed Day' : '',
            'events': const <Map<String, dynamic>>[],
            'classes': <ScheduleItem>[
              if (!off && (d.weekday == 7 || d.weekday == 2)) cls('GEN226', 'Emergence of Bangladesh', '8:30 AM', '10:00 AM', '402'),
              if (!off && (d.weekday == 1 || d.weekday == 3)) cls('ICE217', 'Digital Electronics', '10:10 AM', '12:10 PM', '534'),
              if (d.weekday == 2 || d.weekday == 4)
                cls('ENG102', 'English Composition', '10:10 AM', '11:40 AM', '302', cancelled: d.weekday == 4),
              if (!off && (d.weekday == 1 || d.weekday == 3)) cls('MAT205', 'Linear Algebra', '1:30 PM', '3:00 PM', '218'),
              if (!off && (d.weekday == 7 || d.weekday == 1)) cls('ICE245', 'Algorithms', '3:10 PM', '4:40 PM', '108'),
            ],
          };
        }(),
    ];

Widget screen(List<Map<String, dynamic>> days) => DefaultTabController(
      length: 4,
      initialIndex: 1,
      child: Builder(builder: (context) {
        final c = context.ewuColors;
        return FullGradientScaffold(
          appBar: EWUmateAppBar(
            title: 'Manage Schedule',
            bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              labelPadding: const EdgeInsets.symmetric(horizontal: 12),
              indicatorColor: c.accent,
              indicatorWeight: 3,
              labelColor: c.accent,
              unselectedLabelColor: c.textSecondary,
              labelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: -0.2),
              unselectedLabelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
              tabs: const [Tab(text: 'Upcoming'), Tab(text: 'Week'), Tab(text: 'Past 7 Days'), Tab(text: 'Pending Events')],
            ),
          ),
          body: ScheduleWeekTab(
              days: days, allTasks: const [], onDeleteClass: (_, __) {}, onCancelClass: (_, __) {}, now: () => DateTime(2027, 2, 15, 9)),
        );
      }),
    );

void main() {
  setUpAll(loadBundledFonts);

  for (final dark in [false, true]) {
    testWidgets('week at a glance, ${dark ? 'dark' : 'light'}', (tester) async {
      await pumpPhone(tester, screen(week()), dark: dark);
      expect(find.text('14 Feb to 20 Feb'), findsOneWidget);
      expect(find.text('Digital Electronics'), findsOneWidget, reason: "today's classes are listed under the timetable");
      expect(find.text('English Composition'), findsNothing);
      expect(tester.takeException(), isNull);
      await capture(tester, 'week_${dark ? 'dark' : 'light'}');
    });
  }

  testWidgets('tapping a class shows its day; the arrow opens next week', (tester) async {
    await pumpPhone(tester, screen(week()));
    await tester.tap(find.text('226').last);
    await tester.pumpAndSettle();
    expect(find.text('Tuesday, 16 February'), findsOneWidget);
    expect(find.text('English Composition'), findsOneWidget);

    await tester.tap(find.byTooltip('Next week'));
    await tester.pumpAndSettle();
    expect(find.text('21 Feb to 27 Feb'), findsOneWidget);
    expect(find.text('Shaheed Day'), findsOneWidget);
    await tester.tap(find.byTooltip('This week'));
    await tester.pumpAndSettle();
    expect(find.text('Monday, 15 February'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text, and a week without classes', (tester) async {
    await pumpPhone(tester, screen(week()), size: const Size(360, 740), textScale: 1.35);
    expect(tester.takeException(), isNull);
    await capture(tester, 'week_large_text');
    await pumpPhone(tester, screen([for (final d in week()) {...d, 'classes': <ScheduleItem>[]}]));
    expect(find.text('No classes this week'), findsOneWidget);
    await capture(tester, 'week_empty');
  });
}
