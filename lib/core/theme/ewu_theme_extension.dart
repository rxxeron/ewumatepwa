import 'package:flutter/material.dart';
import 'ewu_tokens.dart';

@immutable
class EwuColors extends ThemeExtension<EwuColors> {
  /// The palette on screen now. The app sets it before it builds (see main.dart).
  static EwuColors current = light;

  final Color primaryNavy;
  final Color surfaceNavyBlue;
  final Color surfaceElevated;
  final Color primaryCyan;
  final Color secondarySoftBlue;
  final Color borderSubtle;
  final Color borderFocus;
  final Color primaryText;
  final Color secondaryText;
  final Color tertiaryText;
  final Color success;
  final Color warning;
  final Color error;
  final Color academic;
  final Color info;
  final bool isDark;

  // Role-based semantic aliases (preferred for new/migrated code)
  Color get bg => primaryNavy;
  Color get surface => surfaceNavyBlue;
  Color get surfaceRaised => surfaceElevated;
  Color get accent => primaryCyan;
  Color get accentSecondary => secondarySoftBlue;
  Color get textPrimary => primaryText;
  Color get textSecondary => secondaryText;
  Color get textTertiary => tertiaryText;
  Color get textMuted => tertiaryText;
  Color get accentAlert => error;
  Color get accentAmber => warning;
  Color get surfaceCardNavy => surfaceElevated;

  /// Text and icons on [accent].
  Color get onAccent => isDark ? const Color(0xFF06203F) : const Color(0xFFFFFFFF);

  /// Quiet fill behind something selected.
  Color get accentTint => isDark ? const Color(0xFF17365C) : const Color(0xFFDDEEFF);

  /// Quiet fill behind a delete or sign-out button.
  Color get errorTint => isDark ? const Color(0xFF571F1C) : const Color(0xFFFFE0DA);

  /// Cards are told apart by their fill, so shadows stay almost invisible.
  Color get shadow => isDark ? const Color(0x33000000) : const Color(0x0A251C3B);

  EwuTone get accentTone => _tone(primaryCyan);
  EwuTone get successTone => _tone(success);
  EwuTone get warningTone => _tone(warning);
  EwuTone get dangerTone => _tone(error);
  EwuTone get infoTone => _tone(info);
  EwuTone get academicTone => _tone(academic);

  /// Six fixed contrast-checked category colors for courses & task types.
  List<Color> get categoryColors => [
        primaryCyan,
        secondarySoftBlue,
        success,
        warning,
        academic,
        info,
      ];

  EwuTone _tone(Color base) => EwuTone(
        fg: base,
        bg: base.withValues(alpha: isDark ? 0.14 : 0.10),
        border: base.withValues(alpha: isDark ? 0.28 : 0.24),
      );

  const EwuColors({
    required this.primaryNavy,
    required this.surfaceNavyBlue,
    required this.surfaceElevated,
    required this.primaryCyan,
    required this.secondarySoftBlue,
    required this.borderSubtle,
    required this.borderFocus,
    required this.primaryText,
    required this.secondaryText,
    required this.tertiaryText,
    required this.success,
    required this.warning,
    required this.error,
    required this.academic,
    required this.info,
    required this.isDark,
  });

  static const dark = EwuColors(
    primaryNavy: Color(0xFF17112A),
    surfaceNavyBlue: Color(0xFF221A3A),
    surfaceElevated: Color(0xFF31274E),
    primaryCyan: Color(0xFF7DB9FF),
    secondarySoftBlue: Color(0xFF7DB9FF),
    borderSubtle: Color(0xFF42375F),
    borderFocus: Color(0xFF7DB9FF),
    primaryText: Color(0xFFFBF6FF),
    secondaryText: Color(0xFFC5BADC),
    tertiaryText: Color(0xFF9C90B8),
    success: Color(0xFF7FE0CE),
    warning: Color(0xFFFFDD7A),
    error: Color(0xFFFFA193),
    academic: Color(0xFFCDBDF7),
    info: Color(0xFF7DB9FF),
    isDark: true,
  );

  static const light = EwuColors(
    primaryNavy: Color(0xFFFFF9F0),
    surfaceNavyBlue: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF4ECE6),
    primaryCyan: Color(0xFF1561BD),
    secondarySoftBlue: Color(0xFF1561BD),
    borderSubtle: Color(0xFFE9DFE0),
    borderFocus: Color(0xFF1561BD),
    primaryText: Color(0xFF251C3B),
    secondaryText: Color(0xFF5B5074),
    tertiaryText: Color(0xFF7B6F93),
    success: Color(0xFF0A7567),
    warning: Color(0xFF8A5A00),
    error: Color(0xFFA3231A),
    academic: Color(0xFF573C9E),
    info: Color(0xFF1561BD),
    isDark: false,
  );

  @override
  EwuColors copyWith({
    Color? primaryNavy,
    Color? surfaceNavyBlue,
    Color? surfaceElevated,
    Color? primaryCyan,
    Color? secondarySoftBlue,
    Color? borderSubtle,
    Color? borderFocus,
    Color? primaryText,
    Color? secondaryText,
    Color? tertiaryText,
    Color? success,
    Color? warning,
    Color? error,
    Color? academic,
    Color? info,
    bool? isDark,
  }) {
    return EwuColors(
      primaryNavy: primaryNavy ?? this.primaryNavy,
      surfaceNavyBlue: surfaceNavyBlue ?? this.surfaceNavyBlue,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      primaryCyan: primaryCyan ?? this.primaryCyan,
      secondarySoftBlue: secondarySoftBlue ?? this.secondarySoftBlue,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderFocus: borderFocus ?? this.borderFocus,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      tertiaryText: tertiaryText ?? this.tertiaryText,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      academic: academic ?? this.academic,
      info: info ?? this.info,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  EwuColors lerp(ThemeExtension<EwuColors>? other, double t) {
    if (other is! EwuColors) return this;
    return EwuColors(
      primaryNavy: Color.lerp(primaryNavy, other.primaryNavy, t) ?? primaryNavy,
      surfaceNavyBlue: Color.lerp(surfaceNavyBlue, other.surfaceNavyBlue, t) ?? surfaceNavyBlue,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t) ?? surfaceElevated,
      primaryCyan: Color.lerp(primaryCyan, other.primaryCyan, t) ?? primaryCyan,
      secondarySoftBlue: Color.lerp(secondarySoftBlue, other.secondarySoftBlue, t) ?? secondarySoftBlue,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
      borderFocus: Color.lerp(borderFocus, other.borderFocus, t) ?? borderFocus,
      primaryText: Color.lerp(primaryText, other.primaryText, t) ?? primaryText,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t) ?? secondaryText,
      tertiaryText: Color.lerp(tertiaryText, other.tertiaryText, t) ?? tertiaryText,
      success: Color.lerp(success, other.success, t) ?? success,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      error: Color.lerp(error, other.error, t) ?? error,
      academic: Color.lerp(academic, other.academic, t) ?? academic,
      info: Color.lerp(info, other.info, t) ?? info,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension EwuThemeContext on BuildContext {
  EwuColors get ewuColors => Theme.of(this).extension<EwuColors>() ?? EwuColors.current;
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}
