import 'package:flutter/material.dart';

import '../../../../../core/models/faculty.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../faculty_card.dart';

/// Who this is: photo, name, position and email. A tap on the email writes one.
class FacultyHeroCard extends StatelessWidget {
  final Faculty faculty;
  final ValueChanged<String> onSendEmail;
  const FacultyHeroCard({super.key, required this.faculty, required this.onSendEmail});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final email = faculty.email ?? '';
    return EwuSurfaceCard(
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            FacultyAvatar(faculty, size: 80),
            const SizedBox(height: EwuSpace.sm),
            Text(faculty.fullName, textAlign: TextAlign.center, style: EwuText.title(c.textPrimary)),
            const SizedBox(height: EwuSpace.xxs),
            Text(
              [faculty.designation ?? '', faculty.department].where((s) => s.isNotEmpty).join(', '),
              textAlign: TextAlign.center,
              style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
            ),
            if (email.isNotEmpty)
              TextButton(
                onPressed: () => onSendEmail(email),
                child: Text(email, textAlign: TextAlign.center, style: EwuText.label(c.accent, weight: FontWeight.w500)),
              ),
          ],
        ),
      ),
    );
  }
}
