import 'package:flutter/material.dart';

import '../../../../../core/models/faculty.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_group.dart';

class FacultyAboutTab extends StatelessWidget {
  final Faculty faculty;
  const FacultyAboutTab({super.key, required this.faculty});

  @override
  Widget build(BuildContext context) {
    final room = faculty.officeRoom ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.xl),
      children: [
        EwuGroup(
          children: [
            if (faculty.shortName.isNotEmpty) _row(context, 'Initials', faculty.shortName),
            _row(context, 'Department', faculty.department),
            if ((faculty.designation ?? '').isNotEmpty) _row(context, 'Position', faculty.designation!),
            _row(context, 'Room', room.isEmpty ? 'Not listed' : room),
          ],
        ),
      ],
    );
  }

  Widget _row(BuildContext context, String name, String value) => EwuRow(caption: name, title: value);
}

/// How to reach them. Never a phone number.
class FacultyContactTab extends StatelessWidget {
  final Faculty faculty;
  final ValueChanged<String> onSendEmail;
  final ValueChanged<String> onOpenUrl;
  const FacultyContactTab({super.key, required this.faculty, required this.onSendEmail, required this.onOpenUrl});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final email = faculty.email ?? '', room = faculty.officeRoom ?? '', page = faculty.profileUrl ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.xl),
      children: [
        EwuGroup(
          children: [
            EwuRow(
              icon: Icons.mail_outline_rounded,
              iconColor: c.accent,
              caption: 'Email',
              title: email.isEmpty ? 'Not listed' : email,
              onTap: email.isEmpty ? null : () => onSendEmail(email),
              trailing: email.isEmpty ? null : EwuRow.chevron(context),
            ),
            EwuRow(
              icon: Icons.meeting_room_outlined,
              iconColor: c.accent,
              caption: 'Room',
              title: room.isEmpty ? 'Not listed' : room,
            ),
            if (page.isNotEmpty)
              EwuRow(
                icon: Icons.public_rounded,
                iconColor: c.accent,
                title: 'University page',
                onTap: () => onOpenUrl(page),
                trailing: EwuRow.chevron(context),
              ),
          ],
        ),
      ],
    );
  }
}
