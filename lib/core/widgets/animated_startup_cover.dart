import 'package:flutter/material.dart';
import '../theme/ewu_theme_extension.dart';
import '../theme/ewu_tokens.dart';
import 'ewu_campus.dart';

/// Shown while the app opens: the campus, the name, and what is happening.
class AnimatedStartupCover extends StatelessWidget {
  final String statusText;
  final Widget? trailing;

  const AnimatedStartupCover({super.key, this.statusText = 'Opening your day', this.trailing});

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return Material(
      color: colors.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: EwuSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EwuCampus(width: 320),
                const SizedBox(height: EwuSpace.lg),
                Text('EWUmate', style: EwuText.display(colors.textPrimary)),
                const SizedBox(height: 6),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    statusText,
                    textAlign: TextAlign.center,
                    style: EwuText.body(colors.textSecondary),
                  ),
                ),
                if (trailing != null) ...[const SizedBox(height: EwuSpace.lg), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
