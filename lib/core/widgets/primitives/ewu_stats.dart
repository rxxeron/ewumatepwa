import 'package:flutter/material.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';
import 'ewu_surface_card.dart';

/// Two numbers a row, each with a word under it.
class EwuStatGrid extends StatelessWidget {
  final List<(String value, String label)> stats;
  const EwuStatGrid(this.stats, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    Widget tile((String, String) s) => Expanded(
          child: EwuSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(s.$1, style: EwuText.title(c.textPrimary, tabular: true)),
                ),
                const SizedBox(height: 2),
                Text(s.$2, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
              ],
            ),
          ),
        );
    return Column(
      children: [
        for (var i = 0; i < stats.length; i += 2) ...[
          if (i > 0) const SizedBox(height: EwuSpace.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tile(stats[i]),
                const SizedBox(width: EwuSpace.sm),
                i + 1 < stats.length ? tile(stats[i + 1]) : const Spacer(),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A big number, what it is out of, a bar and one sentence.
class EwuProgressCard extends StatelessWidget {
  final String value;
  final String of;
  final double progress;
  final String sentence;
  final bool alert;
  final String? note;
  const EwuProgressCard({
    super.key,
    required this.value,
    required this.of,
    required this.progress,
    required this.sentence,
    this.alert = false,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return EwuSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              text: value,
              style: EwuText.display(c.textPrimary, tabular: true).copyWith(fontSize: 38),
              children: [TextSpan(text: '  $of', style: EwuText.body(c.textSecondary))],
            ),
          ),
          const SizedBox(height: EwuSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0, 1),
              minHeight: 8,
              color: alert ? c.error : c.accent,
              backgroundColor: c.surfaceRaised,
            ),
          ),
          const SizedBox(height: EwuSpace.sm),
          Text(sentence, style: EwuText.body(c.textPrimary)),
          if (note != null) ...[
            const SizedBox(height: EwuSpace.xxs),
            Text(note!, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
          ],
        ],
      ),
    );
  }
}

/// A heading over a card, with an optional word on the right.
class EwuHeading extends StatelessWidget {
  final String title;
  final String? side;
  final Color? sideColor;
  const EwuHeading(this.title, {super.key, this.side, this.sideColor});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, EwuSpace.lg, 4, EwuSpace.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(title, style: EwuText.headline(c.textPrimary))),
          if (side != null) const SizedBox(width: EwuSpace.sm),
          if (side != null)
            Flexible(
              child: Text(side!,
                  textAlign: TextAlign.end,
                  style: EwuText.label(sideColor ?? c.textSecondary, weight: FontWeight.w400)),
            ),
        ],
      ),
    );
  }
}
