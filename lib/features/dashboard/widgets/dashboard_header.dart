import 'package:flutter/material.dart';
import '../../../core/widgets/storage_image.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/ewu_campus.dart';

/// Card-contained greeting header for EWUMate Dashboard matching User Profile Card
class DashboardHeader extends StatelessWidget {
  final String greeting;
  final String displayName;
  final String? photoUrl;
  final String? email;
  final VoidCallback onAvatarTap;

  const DashboardHeader({
    super.key,
    required this.greeting,
    required this.displayName,
    this.photoUrl,
    this.email,
    required this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(EwuRadius.card),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: onAvatarTap,
              child: Semantics(
                button: true,
                label: 'Open menu',
                child: StorageAvatar(
                  source: photoUrl,
                  radius: 24,
                  backgroundColor: colors.accentTint,
                  placeholder: Icon(Icons.person, color: colors.accent, size: 24),
                ),
              ),
            ),
            const SizedBox(width: 14),

            // 2. User Info (Greeting, Name, Email, Active Student Pill)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayName,
                    style: EwuText.headline(colors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(greeting, style: EwuText.label(colors.textSecondary, weight: FontWeight.w400)),
                ],
              ),
            ),

            const SizedBox(width: 10),

            const EwuCampus(width: 84, expandable: true),
          ],
        ),
      ),
    );
  }
}
