import 'package:flutter/material.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/widgets/animated_progress_ring.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';

/// How much of the degree is done, in a ring.
class DegreeHeroCard extends StatelessWidget {
  final double earnedCredits;
  final double requiredCredits;
  final int coursesDone;
  final String programName;
  final String track;

  const DegreeHeroCard({
    super.key,
    required this.earnedCredits,
    required this.requiredCredits,
    required this.coursesDone,
    required this.programName,
    required this.track,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final progress = requiredCredits > 0 ? (earnedCredits / requiredCredits).clamp(0.0, 1.0) : 0.0;
    return EwuSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: EwuSpace.xl),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                AnimatedProgressRing(progress: progress, size: 140, strokeWidth: 7),
                SizedBox(
                  width: 104,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text('${(progress * 100).floor()}%', style: EwuText.display(c.textPrimary, tabular: true)),
                        Text('done', style: EwuText.label(c.textSecondary, weight: FontWeight.w500)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: EwuSpace.md),
            Text(programName, textAlign: TextAlign.center, style: EwuText.headline(c.textPrimary)),
            const SizedBox(height: EwuSpace.xxs),
            Text(
              '${MarksNeeded.number(earnedCredits)} of ${MarksNeeded.number(requiredCredits)} credits, $coursesDone courses',
              textAlign: TextAlign.center,
              style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
            ),
            Text(track, style: EwuText.label(c.textMuted, weight: FontWeight.w400)),
          ],
        ),
      ),
    );
  }
}
