import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/models/faculty_office_hour.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/utils/error_utils.dart';
import '../../../../../core/widgets/ewu_campus.dart';
import '../../../../../core/widgets/primitives/ewu_group.dart';
import 'faculty_courses_tab.dart' show FacultyTabMessage;

/// When this teacher is in the office. A tap shows the photo a student sent.
class FacultyOfficeHoursTab extends StatelessWidget {
  final AsyncValue<List<FacultyOfficeHour>> officeHoursAsync;

  /// The room in the directory, used when no student gave one.
  final String? officeRoom;
  final ValueChanged<String> onOpenUrl;
  const FacultyOfficeHoursTab({super.key, required this.officeHoursAsync, required this.onOpenUrl, this.officeRoom});

  static const _week = ['sat', 'sun', 'mon', 'tue', 'wed', 'thu', 'fri'];
  static int _order(FacultyOfficeHour h) => _week.indexWhere(h.day.toLowerCase().startsWith);

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return officeHoursAsync.when(
      loading: () => const EwuLoading(),
      error: (e, _) => FacultyTabMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load the office hours',
        text: AuthErrorUtils.getFriendlyMessage(e),
      ),
      data: (hours) {
        if (hours.isEmpty) {
          return const FacultyTabMessage(
            icon: Icons.schedule_rounded,
            title: 'No office hours yet',
            text: 'Know them? Send a photo of the notice and help everyone.',
          );
        }
        final sorted = [...hours]..sort((a, b) => _order(a).compareTo(_order(b)));
        final room = hours.map((h) => h.officeRoom ?? '').where((r) => r.isNotEmpty).firstOrNull ?? officeRoom ?? '';
        return ListView(
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.xl),
          children: [
            EwuGroup(
              children: [
                for (final h in sorted)
                  () {
                    final proof = h.driveFileId.isNotEmpty && h.driveFileId != 'unknown';
                    return EwuRow(
                      title: h.day,
                      subtitle: proof ? 'See the notice' : null,
                      onTap: proof ? () => onOpenUrl('https://drive.google.com/file/d/${h.driveFileId}/view') : null,
                      trailing: Text('${h.startTime} to ${h.endTime}',
                          style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                    );
                  }(),
                if (room.isNotEmpty)
                  EwuRow(title: 'Room', trailing: Text(room, style: EwuText.label(c.textSecondary, weight: FontWeight.w400))),
              ],
            ),
          ],
        );
      },
    );
  }
}
