import 'package:flutter/material.dart';
import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';
import 'ewu_pill_button.dart';

/// A standardized, friendly student empty state component.
class EwuEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? accentColor;

  const EwuEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    String? actionLabel,
    VoidCallback? onAction,
    String? ctaLabel,
    VoidCallback? onCtaPressed,
    this.accentColor,
  })  : actionLabel = actionLabel ?? ctaLabel,
        onAction = onAction ?? onCtaPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final primaryAccent = accentColor ?? colors.primaryCyan;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 52, color: primaryAccent),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: EwuText.title(colors.textPrimary),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: EwuText.body(colors.textSecondary),
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              EwuPillButton(
                label: actionLabel!,
                onPressed: onAction,
                
              ),
            ],
          ],
        ),
      ),
    );
  }
}
