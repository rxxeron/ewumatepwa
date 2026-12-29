import 'package:ewumate/core/academics/academic_stats.dart' show AcademicTotals;
import 'package:flutter/material.dart';

import '../../../../core/models/profile.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';

/// A titled group of profile rows in one card.
class ProfileSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const ProfileSection({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(title, style: EwuText.headline(context.ewuColors.textPrimary)),
          ),
          EwuGroup(children: children),
        ],
      ),
    );
  }
}

/// A labelled value; with [onTap] a pencil shows that it can be changed.
class ProfileInfoTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;
  const ProfileInfoTile({super.key, required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) => EwuRow(
        caption: label,
        title: value,
        onTap: onTap,
        trailing: onTap == null
            ? null
            : Icon(Icons.edit_rounded, size: 20, color: context.ewuColors.textMuted, semanticLabel: 'Change'),
      );
}

/// A row that opens something (settings, feedback, change password).
class ProfileActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  const ProfileActionTile({super.key, required this.icon, required this.title, required this.onTap, this.subtitle});

  @override
  Widget build(BuildContext context) =>
      EwuRow(icon: icon, title: title, subtitle: subtitle, onTap: onTap, trailing: EwuRow.chevron(context));
}

/// CGPA, credits, completed courses and current credits in one calm card.
class ProfileStatsGrid extends StatelessWidget {
  final Profile profile;
  final int coursesDone;

  /// Computed on the device; falls back to the profile's server values.
  final AcademicTotals? totals;
  const ProfileStatsGrid({super.key, required this.profile, required this.coursesDone, this.totals});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final stats = [
      ((totals?.cgpa ?? profile.cgpa ?? 0).toStringAsFixed(2), 'CGPA'),
      ((totals?.creditsEarned ?? profile.totalCreditsEarned ?? 0).toStringAsFixed(1), 'Credits'),
      ('$coursesDone', 'Done'),
      (profile.enrolledCredits.toStringAsFixed(1), 'Now'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: EwuSurfaceCard(
        child: Row(
          children: [
            for (final (value, label) in stats)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: EwuText.title(colors.textPrimary, tabular: true)),
                    const SizedBox(height: 2),
                    Text(label, style: EwuText.label(colors.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
