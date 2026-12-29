import 'package:flutter/material.dart';
import 'ewu_theme_extension.dart';

/// The palette of the theme in use, for code that has no [BuildContext].
/// Prefer `context.ewuColors` in widgets. These follow light and dark mode too:
/// they are getters, so they can not be part of a `const` expression.
abstract final class AppColors {
  static EwuColors get _c => EwuColors.current;

  // Page, card, raised
  static Color get primaryNavy => _c.bg;
  static Color get surfaceNavyBlue => _c.surface;
  static Color get surfaceElevated => _c.surfaceRaised;

  // The one accent, and the colour of text and icons on it
  static Color get primaryCyan => _c.accent;
  static Color get secondarySoftBlue => _c.accentSecondary;
  static Color get onAccent => _c.onAccent;

  // Text
  static Color get primaryText => _c.textPrimary;
  static Color get secondaryText => _c.textSecondary;
  static Color get mutedText => _c.textMuted;

  // Lines and shadows
  static Color get line => _c.borderSubtle;
  static Color get shadow => _c.shadow;

  // Status
  static Color get success => _c.success;
  static Color get warning => _c.warning;
  static Color get error => _c.error;
  static Color get academic => _c.academic;
  static Color get info => _c.info;
}
