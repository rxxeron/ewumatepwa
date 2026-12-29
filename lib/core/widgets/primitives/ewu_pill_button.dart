import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';

enum EwuButtonVariant { primary, secondary, danger, ghost }

/// The app's button. One per screen should be [EwuButtonVariant.primary].
class EwuPillButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final EwuButtonVariant variant;
  final bool isLoading;
  final bool isFullWidth;
  final EdgeInsetsGeometry padding;
  final double height;
  final double? fontSize;

  const EwuPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.variant = EwuButtonVariant.primary,
    this.isLoading = false,
    this.isFullWidth = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    this.height = 48.0,
    this.fontSize,
  });

  @override
  State<EwuPillButton> createState() => _EwuPillButtonState();
}

class _EwuPillButtonState extends State<EwuPillButton> {
  bool _isPressed = false;

  void _handleTapDown(TapDownDetails _) {
    if (widget.onPressed != null && !widget.isLoading) {
      setState(() => _isPressed = true);
    }
  }

  void _handleTapUp(TapUpDetails _) {
    if (widget.onPressed != null && !widget.isLoading) {
      setState(() => _isPressed = false);
    }
  }

  void _handleTapCancel() {
    if (widget.onPressed != null && !widget.isLoading) {
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final isEnabled = widget.onPressed != null && !widget.isLoading;

    Color bg;
    Color fg;

    switch (widget.variant) {
      case EwuButtonVariant.primary:
        // Off: a quiet button whose words can still be read, in light and dark.
        final off = widget.onPressed == null && !widget.isLoading;
        bg = off ? colors.surfaceElevated : colors.primaryCyan;
        fg = off ? colors.secondaryText : colors.onAccent;
        break;
      case EwuButtonVariant.secondary:
        bg = colors.surfaceElevated;
        fg = colors.primaryText;
        break;
      case EwuButtonVariant.danger:
        bg = colors.errorTint;
        fg = colors.error;
        break;
      case EwuButtonVariant.ghost:
        bg = Colors.transparent;
        fg = colors.secondaryText;
        break;
    }

    Widget content = Row(
      mainAxisSize: widget.isFullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
          const SizedBox(width: 10),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 18, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(child: Text(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            color: fg,
            fontSize: widget.fontSize ?? 14,
            fontWeight: FontWeight.w600,
          ),
        )),
        if (widget.trailingIcon != null && !widget.isLoading) ...[
          const SizedBox(width: 10),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: fg.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(widget.trailingIcon, size: 13, color: fg),
          ),
        ],
      ],
    );

    return Semantics(
      button: true,
      enabled: isEnabled,
      child: GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      onTap: isEnabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onPressed!();
            }
          : null,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
        child: Container(
          height: widget.height,
          padding: widget.padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(EwuRadius.control),
          ),
          alignment: Alignment.center,
          child: content,
        ),
      ),
    ));
  }
}
