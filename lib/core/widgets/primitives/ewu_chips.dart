import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';

/// One line of choices that filter a list. It scrolls sideways.
class EwuChips<T> extends StatelessWidget {
  final Map<T, String> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final EdgeInsets padding;
  const EwuChips({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: EwuSpace.lg),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          children: [
            for (final (i, e) in items.entries.indexed) ...[
              if (i > 0) const SizedBox(width: EwuSpace.xs),
              Semantics(
                button: true,
                selected: e.key == selected,
                child: Material(
                  color: e.key == selected ? c.accent : c.surfaceRaised,
                  borderRadius: BorderRadius.circular(EwuRadius.card),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelected(e.key);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Text(e.value, style: EwuText.label(e.key == selected ? c.onAccent : c.textSecondary)),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
