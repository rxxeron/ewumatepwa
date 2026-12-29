import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'ewu_page_transitions.dart';
import 'ewu_theme_extension.dart';
import 'ewu_tokens.dart';
import 'package:flutter/services.dart';

class AppTheme {
  static ThemeData get darkTheme => _buildTheme(EwuColors.dark);
  static ThemeData get lightTheme => _buildTheme(EwuColors.light);

  static ThemeData _buildTheme(EwuColors c) {
    final base = c.isDark ? ThemeData.dark() : ThemeData.light();
    final interBase = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: c.textPrimary,
      displayColor: c.textPrimary,
    );

    return base.copyWith(
      scaffoldBackgroundColor: c.bg,
      extensions: [c],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: EwuPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(), // keeps swipe-back
        },
      ),
      textTheme: interBase.copyWith(
        displaySmall: EwuText.display(c.textPrimary),
        headlineMedium: EwuText.title(c.textPrimary),
        titleMedium: EwuText.headline(c.textPrimary),
        bodyMedium: EwuText.body(c.textPrimary),
        labelLarge: EwuText.label(c.textPrimary),
        bodySmall: EwuText.caption(c.textSecondary),
      ),
      colorScheme: (c.isDark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary: c.accent,
        secondary: c.accentSecondary,
        onPrimary: c.onAccent,
        onSecondary: c.onAccent,
        surface: c.surface,
        onSurface: c.textPrimary,
        onSurfaceVariant: c.textSecondary,
        error: c.error,
        onError: c.isDark ? c.bg : Colors.white,
        outline: c.borderSubtle,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // A see-through bar would be taken for a dark one: white clock on cream.
        systemOverlayStyle: c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: c.textPrimary),
        titleTextStyle: EwuText.title(c.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(EwuRadius.card),
        ),
        elevation: 0,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceRaised,
        selectedColor: c.accent,
        disabledColor: Colors.transparent,
        labelStyle: EwuText.label(c.textSecondary),
        secondaryLabelStyle: EwuText.label(c.onAccent),
        showCheckmark: false,
        shape: const StadiumBorder(),
        side: BorderSide.none,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(EwuRadius.sheet)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        hintStyle: EwuText.body(c.textMuted),
        prefixIconColor: c.textSecondary,
        contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EwuRadius.control),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EwuRadius.control),
          borderSide: BorderSide(color: c.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(EwuRadius.control),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: _button(c.accent, c.onAccent)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _button(c.accent, c.onAccent)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: _button(c.surfaceRaised, c.textPrimary)),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.accent, textStyle: EwuText.label(c.accent)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.accent,
        unselectedLabelColor: c.textSecondary,
        labelStyle: EwuText.label(c.accent),
        unselectedLabelStyle: EwuText.label(c.textSecondary),
        dividerColor: c.borderSubtle,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: c.accent, width: 3),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.onAccent : c.surface),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.accent : c.borderSubtle),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      dividerTheme: DividerThemeData(color: c.borderSubtle, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.sheet)),
        titleTextStyle: EwuText.title(c.textPrimary),
        contentTextStyle: EwuText.body(c.textSecondary),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        elevation: 3,
        shadowColor: c.shadow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.control)),
        textStyle: EwuText.body(c.textPrimary),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.textPrimary,
        contentTextStyle: EwuText.label(c.bg, weight: FontWeight.w500),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.control)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.surfaceRaised),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.25),
        selectionHandleColor: c.accent,
      ),
    );
  }

  static ButtonStyle _button(Color bg, Color fg) => FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: bg.withValues(alpha: 0.4),
        disabledForegroundColor: fg.withValues(alpha: 0.7),
        elevation: 0,
        shadowColor: Colors.transparent,
        side: BorderSide.none,
        minimumSize: const Size(48, 48),
        textStyle: EwuText.label(fg).copyWith(fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.control)),
      );
}
