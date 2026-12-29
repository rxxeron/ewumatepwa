import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/models/models/scholarship_rule_model.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../semester_summary_providers.dart';
import 'cgpa_hero_dial_card.dart' show scholarshipTiers;

/// The scholarship the student is aiming for: one of three.
class ScholarshipSelectorCard extends ConsumerWidget {
  final ScholarshipRule? policy;
  const ScholarshipSelectorCard({super.key, required this.policy});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    final tiers = scholarshipTiers(policy);
    final target = ref.watch(scholarshipTargetProvider);
    final picked = tiers.any((t) => t.name == target) ? target : tiers.first.name;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in tiers.indexed) ...[
            if (i > 0) const SizedBox(width: EwuSpace.xs),
            Expanded(
              child: Semantics(
                button: true,
                selected: t.name == picked,
                child: Material(
                  color: t.name == picked ? c.accent : c.surface,
                  borderRadius: BorderRadius.circular(EwuRadius.card),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(scholarshipTargetProvider.notifier).updateTarget(t.name);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(t.name.replaceFirst(' 100%', ''),
                              textAlign: TextAlign.center,
                              style: EwuText.label(t.name == picked ? c.onAccent : c.textPrimary)),
                          const SizedBox(height: 2),
                          Text(t.min.toStringAsFixed(2),
                              style: EwuText.label(t.name == picked ? c.onAccent : c.textSecondary,
                                  weight: FontWeight.w400, tabular: true)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
