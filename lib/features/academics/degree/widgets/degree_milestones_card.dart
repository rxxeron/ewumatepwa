import 'package:flutter/material.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';

/// The three stages of a degree and where the student is now.
class DegreeMilestonesCard extends StatelessWidget {
  final double progress;
  const DegreeMilestonesCard({super.key, required this.progress});

  static const _stages = [
    ('Foundation and general education', 'Core maths, English and science', 0.30),
    ('Core major courses', 'Your department\'s main courses', 0.75),
    ('Final project and electives', 'Last year', 1.0),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final now = _stages.indexWhere((s) => progress < s.$3);
    return EwuSurfaceCard(
      child: Column(
        children: [
          for (final (i, s) in _stages.indexed) ...[
            if (i > 0) const SizedBox(height: EwuSpace.md),
            Row(
              children: [
                Icon(
                  now == -1 || i < now
                      ? Icons.check_circle_rounded
                      : (i == now ? Icons.timelapse_rounded : Icons.circle_outlined),
                  color: now == -1 || i <= now ? c.accent : c.textMuted,
                  size: 24,
                  semanticLabel: now == -1 || i < now ? 'Done' : (i == now ? 'Now' : 'Later'),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.$1, style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                      Text(i == now ? 'You are here' : s.$2,
                          style: EwuText.label(i == now ? c.accent : c.textSecondary, weight: FontWeight.w400)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
