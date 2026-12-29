import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';

/// A plain card: told apart from the page by its fill, with a border only for
/// keyboard focus or when a screen asks for one.
class EwuSurfaceCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;

  const EwuSurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(EwuSpace.md),
    this.margin,
    this.borderRadius = EwuRadius.card,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
  });

  @override
  State<EwuSurfaceCard> createState() => _EwuSurfaceCardState();
}

class _EwuSurfaceCardState extends State<EwuSurfaceCard> {
  bool _isPressed = false;
  bool _focused = false;

  void _activate() {
    HapticFeedback.selectionClick();
    widget.onTap!();
  }

  void _handleTapDown(TapDownDetails _) {
    if (widget.onTap != null) {
      setState(() => _isPressed = true);
    }
  }

  void _handleTapUp(TapUpDetails _) {
    if (widget.onTap != null) {
      setState(() => _isPressed = false);
    }
  }

  void _handleTapCancel() {
    if (widget.onTap != null) {
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final bgColor = widget.backgroundColor ?? colors.surfaceNavyBlue;
    // Keyboard focus shows as an accent border.
    final bColor = _focused ? colors.accent : (widget.borderColor ?? Colors.transparent);

    Widget cardContent = Container(
      margin: widget.margin,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: bColor, width: widget.borderWidth),
      ),
      child: widget.child,
    );

    if (widget.onTap != null) {
      // Focusable and activated by Enter or Space, like an InkWell.
      return FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          // Space sends ActivateIntent; Enter sends ButtonActivateIntent on web.
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _activate()),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => _activate()),
        },
        child: Semantics(
          button: true,
          child: GestureDetector(
            onTapDown: _handleTapDown,
            onTapUp: _handleTapUp,
            onTapCancel: _handleTapCancel,
            onTap: _activate,
            behavior: HitTestBehavior.opaque,
            child: AnimatedScale(
              scale: _isPressed ? 0.98 : 1.0,
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOutCubic,
              child: cardContent,
            ),
          ),
        ),
      );
    }

    return cardContent;
  }
}
