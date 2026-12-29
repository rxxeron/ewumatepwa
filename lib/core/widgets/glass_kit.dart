import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/ewu_theme_extension.dart';
import '../theme/ewu_tokens.dart';

/// The app's page: one plain colour, with the back handling every screen shares.
/// Decides what "back" does on the page below it, for the phone's back button
/// and for the arrow in the bar. Not a [PopScope]: the page has one already, and
/// two would both answer.
class EwuBack extends InheritedWidget {
  /// Null for the normal way back.
  final VoidCallback? onBack;
  const EwuBack({super.key, required this.onBack, required super.child});

  static VoidCallback? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<EwuBack>()?.onBack;

  @override
  bool updateShouldNotify(EwuBack old) => old.onBack != onBack;
}

class FullGradientScaffold extends StatelessWidget {
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? drawer;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final GlobalKey<ScaffoldState>? scaffoldKey;
  final bool autoHandleBack;
  final VoidCallback? onBackOverride;

  /// Inside another screen (a tab of a hub): no background of its own and no
  /// back handling; the host screen owns both.
  final bool embedded;

  static DateTime? _lastBackPressTime;

  const FullGradientScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.drawer,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.scaffoldKey,
    this.autoHandleBack = true,
    this.onBackOverride,
    this.embedded = false,
  });

  static void _showExitSnackBar(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.removeCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.info_outline_rounded,
                color: context.ewuColors.accent, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Press back again to exit EWUmate',
                style: EwuText.label(context.ewuColors.textPrimary, weight: FontWeight.w500),
              ),
            ),
          ],
        ),
        backgroundColor: context.ewuColors.surfaceRaised,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: context.ewuColors.accent.withValues(alpha: 0.2),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        bottomNavigationBar: bottomNavigationBar,
        floatingActionButton: floatingActionButton,
        body: body,
      );
    }
    final colors = context.ewuColors;
    final onBack = onBackOverride ?? EwuBack.of(context);
    return Stack(
      children: [
        // The page colour
        Positioned.fill(
          child: ColoredBox(color: colors.bg),
        ),
        // Scaffold on top with smart back handling
        () {
          Widget scaffold = Scaffold(
            key: scaffoldKey,
            backgroundColor: Colors.transparent,
            appBar: appBar,
            drawer: drawer,
            bottomNavigationBar: bottomNavigationBar,
            floatingActionButton: floatingActionButton,
            body: body,
          );

          if (autoHandleBack) {
            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (bool didPop, dynamic result) {
                if (didPop) return;

                if (onBack != null) {
                  onBack();
                  return;
                }

                // 1. If drawer is open on this scaffold or ancestor scaffold, close it
                if (scaffoldKey?.currentState?.isDrawerOpen == true) {
                  scaffoldKey?.currentState?.closeDrawer();
                  return;
                }
                final parentScaffold = Scaffold.maybeOf(context);
                if (parentScaffold?.isDrawerOpen == true) {
                  parentScaffold?.closeDrawer();
                  return;
                }

                // 2. If there are stacked routes to pop, pop it
                if (context.canPop()) {
                  context.pop();
                  return;
                }

                // 3. Fallback routing based on current path
                String currentPath = '';
                try {
                  currentPath = GoRouterState.of(context).uri.path;
                } catch (_) {}

                // Auth flow
                if (currentPath == '/login' || currentPath == '/') {
                  final now = DateTime.now();
                  if (_lastBackPressTime != null &&
                      now.difference(_lastBackPressTime!) < const Duration(seconds: 2)) {
                    SystemNavigator.pop();
                  } else {
                    _lastBackPressTime = now;
                    _showExitSnackBar(context);
                  }
                  return;
                }

                if (currentPath == '/register' ||
                    currentPath == '/forgot-password' ||
                    currentPath == '/reset-password') {
                  context.go('/login');
                  return;
                }

                // Dashboard / Home root: double-tap to exit
                if (currentPath == '/dashboard' || currentPath.isEmpty) {
                  final now = DateTime.now();
                  if (_lastBackPressTime != null &&
                      now.difference(_lastBackPressTime!) < const Duration(seconds: 2)) {
                    SystemNavigator.pop();
                  } else {
                    _lastBackPressTime = now;
                    _showExitSnackBar(context);
                  }
                  return;
                }

                // For all other secondary tabs/pages without pop history, return to Dashboard
                context.go('/dashboard');
              },
              child: scaffold,
            );
          }

          return scaffold;
        }(),
      ],
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width; // Made nullable to allow content-sized width in Row
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blur;
  final double opacity;
  final double borderRadius;
  final double borderWidth;
  final Color? borderColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress; // Added support
  final Color? color;

  const GlassContainer({
    super.key,
    required this.child,
    this.width, // Removed default double.infinity to prevent layout issues
    this.height,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    // Default 0: a backdrop blur per card was the main cost of scrolling lists.
    this.blur = 0,
    this.opacity = 0.1,
    this.borderRadius = 20,
    this.borderWidth = 1.0,
    this.borderColor,
    this.color,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        // A plain card, unless the screen gave it a tint of its own.
        color: color == null ? context.ewuColors.surface : color!.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(borderRadius),
        border: borderColor == null ? null : Border.all(color: borderColor!, width: borderWidth),
      ),
      child: child,
    );

    Widget content = Container(
      margin: margin,
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        // No BackdropFilter at all when not blurring: even sigma 0 costs an offscreen layer.
        child: blur > 0
            ? BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: surface)
            : surface,
      ),
    );

    if (onTap != null || onLongPress != null) {
      return GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: content,
      );
    }
    return content;
  }
}
