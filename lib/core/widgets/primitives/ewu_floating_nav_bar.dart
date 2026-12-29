import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';

class EwuNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const EwuNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

/// Floating bottom bar. Only the open tab shows its name; the others are read
/// out by screen readers and shown as a tooltip.
class EwuFloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onItemSelected;
  final List<EwuNavItem> items;

  const EwuFloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onItemSelected,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(EwuSpace.md, EwuSpace.xs, EwuSpace.md, EwuSpace.sm),
        child: RepaintBoundary(
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(EwuSpace.xs),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(32),
              boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 16, offset: const Offset(0, 4))],
            ),
            child: Row(
              children: [
                for (final (index, item) in items.indexed)
                  _NavBarItem(
                    item: item,
                    isSelected: index == currentIndex,
                    onTap: () {
                      if (index == currentIndex) return;
                      HapticFeedback.selectionClick();
                      onItemSelected(index);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  final EwuNavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavBarItem({required this.item, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final fg = isSelected ? colors.onAccent : colors.textMuted;

    return Expanded(
      // The open tab needs room for its name.
      flex: isSelected ? 23 : 10,
      child: Semantics(
        selected: isSelected,
        button: true,
        label: item.label,
        excludeSemantics: true,
        child: Tooltip(
          message: item.label,
          excludeFromSemantics: true,
          child: Material(
            color: isSelected ? colors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(isSelected ? item.activeIcon : item.icon, size: 22, color: fg),
                    if (isSelected) ...[
                      const SizedBox(width: EwuSpace.xs),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(item.label, maxLines: 1, style: EwuText.label(fg).copyWith(fontSize: 14)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
