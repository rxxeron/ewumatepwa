import 'package:flutter/material.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';

/// How many of each grade a student has, best grade first.
class GradeDistributionChart extends StatelessWidget {
  final Map<String, int> gradeCounts;
  final String? title;

  const GradeDistributionChart({super.key, required this.gradeCounts, this.title});

  static const _order = ['A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D+', 'D', 'F'];

  /// The usual grades, plus the rarer ones only when the student has them.
  static List<String> shown(Map<String, int> counts) => [
        for (final g in _order)
          if (!const {'C-', 'D+', 'D', 'F'}.contains(g) || (counts[g] ?? 0) > 0) g,
      ];

  static int total(Map<String, int> counts) => _order.fold(0, (sum, g) => sum + (counts[g] ?? 0));

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final grades = shown(gradeCounts);
    final most = grades.fold(1, (m, g) => (gradeCounts[g] ?? 0) > m ? gradeCounts[g]! : m);
    return EwuSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(title!, style: EwuText.headline(c.textPrimary)),
            const SizedBox(height: EwuSpace.md),
          ],
          Semantics(
            label: [for (final g in grades) if ((gradeCounts[g] ?? 0) > 0) '${gradeCounts[g]} $g'].join(', '),
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final g in grades)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomCenter,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text((gradeCounts[g] ?? 0) > 0 ? '${gradeCounts[g]}' : ' ',
                                style: EwuText.label(c.textPrimary, tabular: true)),
                            const SizedBox(height: 4),
                            Container(
                              width: 26,
                              height: (gradeCounts[g] ?? 0) == 0 ? 4 : 14 + 74 * gradeCounts[g]! / most,
                              decoration: BoxDecoration(
                                color: (gradeCounts[g] ?? 0) == 0 ? c.surfaceRaised : (g == 'F' ? c.error : c.accent),
                                borderRadius: BorderRadius.circular((gradeCounts[g] ?? 0) == 0 ? 2 : 6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(g, style: EwuText.label(c.textSecondary, weight: FontWeight.w500)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
