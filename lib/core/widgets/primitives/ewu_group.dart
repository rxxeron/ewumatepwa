import 'package:flutter/material.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';

/// Rows that belong together, in one card with thin lines between them.
class EwuGroup extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  /// The card's colour where the page itself is already white, as in a sheet.
  final Color? color;
  const EwuGroup({super.key, required this.children, this.margin = EdgeInsets.zero, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: margin,
      child: Material(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: c.borderSubtle),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// One line of an [EwuGroup]. [caption] is the small text above the value,
/// [subtitle] the one below it.
class EwuRow extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String? caption;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const EwuRow({
    super.key,
    required this.title,
    this.icon,
    this.iconColor,
    this.caption,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  /// The arrow of a row that opens something.
  static Widget chevron(BuildContext context) =>
      Icon(Icons.chevron_right_rounded, color: context.ewuColors.textMuted);

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: iconColor ?? c.textSecondary),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption != null)
                      Text(caption!, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                    Text(title, style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                    if (subtitle != null)
                      Text(subtitle!, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}
