import 'package:ewumate/features/dashboard/widgets/dashboard_schedule_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bundled_fonts.dart';
import 'support/design_frame.dart';

Widget page(Map<String, dynamic> data) => Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: DashboardScheduleTimeline(
            data: {'schedule': const [], 'targetDate': DateTime.now(), ...data},
            onScheduleManagerTap: () {},
            onMarkAttendance: (_) {},
          ),
        ),
      ),
    );

void main() {
  setUpAll(loadBundledFonts);

  screens('day_off_break', () => page({'status': 'holiday', 'reason': 'Semester Break'}), then: (t) async {
    expect(find.byIcon(Icons.celebration_rounded), findsOneWidget);
    expect((t.getCenter(find.text('Semester Break')).dx - t.getCenter(find.byType(Scaffold)).dx).abs(), lessThan(1));
  });
  screens('day_off_free', () => page({'status': 'chill'}), then: (t) async {
    expect(find.byIcon(Icons.coffee_rounded), findsOneWidget);
  });
  screens('day_off_done', () => page({'status': 'normal'}), then: (t) async {
    expect(find.text('No more classes today'), findsOneWidget);
  });
}
