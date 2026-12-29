import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/ewu_theme_extension.dart';

enum AppSnackKind { info, success, error, warning }

/// The one way screens show a short message: floating, themed, replaces any
/// message already showing. Safe to call after an await (checks `mounted`).
void showAppSnackBar(
  BuildContext context,
  String message, {
  AppSnackKind kind = AppSnackKind.info,
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final colors = context.ewuColors;
  final bg = switch (kind) {
    AppSnackKind.success => colors.success,
    AppSnackKind.error => colors.error,
    AppSnackKind.warning => colors.warning,
    AppSnackKind.info => colors.surfaceElevated,
  };
  final fg = kind == AppSnackKind.info ? colors.primaryText : Colors.white;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.sora(color: fg, fontSize: 13)),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        duration: duration,
        action: action,
      ),
    );
}

/// The one way screens open a bottom sheet: scroll-controlled, keyboard-aware,
/// rounded and themed, with a drag handle.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool useRootNavigator = true,
  bool showHandle = true,
  double maxHeightFactor = 0.92,
}) {
  final colors = context.ewuColors;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    backgroundColor: colors.surfaceNavyBlue,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor),
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showHandle)
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.borderSubtle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          Flexible(child: builder(sheetContext)),
        ],
      ),
    ),
  );
}
