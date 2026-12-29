import 'package:flutter/material.dart';

import '../../../../core/models/models/scholarship_rule_model.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/marks_needed.dart';
import '../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../core/widgets/primitives/ewu_stats.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../semester_summary_providers.dart';
import 'cgpa_hero_dial_card.dart' show scholarshipTiers;

/// The scholarship a student has earned, and how far the others are.
class AwardsStatusCard extends StatelessWidget {
  final List<ScholarshipAward> awards;
  final ScholarshipRule? policy;
  final double cgpa;
  const AwardsStatusCard({super.key, required this.awards, required this.policy, required this.cgpa});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final latest = awards.lastOrNull;
    final credits = MarksNeeded.number(policy?.annualCreditsRequired ?? 30);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(latest == null ? 'No scholarship yet' : 'You qualify for ${MarksNeeded.number(latest.waiver)}% off',
            style: EwuText.display(c.textPrimary)),
        const SizedBox(height: EwuSpace.xs),
        Text(
          latest == null
              ? 'Finish $credits credits in a year with one of these CGPAs. The university makes the final decision.'
              : 'For year ${latest.forYear}. The university makes the final decision.',
          style: EwuText.body(c.textSecondary),
        ),
        const SizedBox(height: EwuSpace.md),
        for (final t in scholarshipTiers(policy).reversed)
          EwuSurfaceCard(
            margin: const EdgeInsets.only(bottom: EwuSpace.sm),
            padding: EdgeInsets.zero,
            child: () {
              final short = double.parse((t.min - cgpa).toStringAsFixed(2));
              final status = Text(short <= 0 ? 'CGPA reached' : '${short.toStringAsFixed(2)} to go',
                  style: EwuText.label(short <= 0 ? c.success : c.warning, weight: FontWeight.w500));
              // With large text the status goes under the row, not beside it.
              final large = MediaQuery.textScalerOf(context).scale(14) > 16;
              return Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EwuRow(
                      icon: Icons.workspace_premium_outlined,
                      iconColor: short <= 0 ? c.success : c.warning,
                      title: t.name.replaceFirst(' 100%', ''),
                      subtitle: 'CGPA ${t.min.toStringAsFixed(2)}, ${MarksNeeded.number(t.waiver)}% off tuition',
                      trailing: large ? null : status,
                    ),
                    if (large) Padding(padding: const EdgeInsets.fromLTRB(52, 0, 16, 14), child: status),
                  ],
                ),
              );
            }(),
          ),
        if (awards.isNotEmpty) ...[
          const EwuHeading('What you earned'),
          EwuGroup(
            children: [
              for (final a in awards.reversed)
                EwuRow(
                  title: '${a.tier.replaceFirst(' 100%', '')}, year ${a.forYear}',
                  subtitle: a.reason,
                  trailing:
                      Text('${MarksNeeded.number(a.waiver)}%', style: EwuText.headline(c.textPrimary, tabular: true)),
                ),
            ],
          ),
        ],
        const SizedBox(height: EwuSpace.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: c.textSecondary),
            const SizedBox(width: EwuSpace.xs),
            Expanded(
              child: Text("Levels follow your programme's scholarship policy.",
                  style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
            ),
          ],
        ),
      ],
    );
  }
}
