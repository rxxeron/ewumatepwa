import 'package:flutter/material.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';

/// A day without classes. A holiday or semester break gets confetti that falls
/// once into place; any other free day gets a cup of coffee.
class DayOffCard extends StatelessWidget {
  final String title;
  final String text;
  final bool holiday;
  const DayOffCard({super.key, required this.title, required this.text, this.holiday = false});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final still = MediaQuery.disableAnimationsOf(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: EwuSpace.lg, vertical: 26),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent.withValues(alpha: 0.14)),
            child: Icon(holiday ? Icons.celebration_rounded : Icons.coffee_rounded, size: 36, color: c.accent),
          ),
          const SizedBox(height: EwuSpace.md),
          Text(title, textAlign: TextAlign.center, style: EwuText.title(c.textPrimary)),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: EwuText.body(c.textSecondary)),
        ],
      ),
    );
    return EwuSurfaceCard(
      padding: EdgeInsets.zero,
      child: SizedBox(
        width: double.infinity,
        child: !holiday
            ? content
            : ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: still ? 1 : 0, end: 1),
                  duration: still ? Duration.zero : const Duration(milliseconds: 1400),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, child) => CustomPaint(painter: _Confetti(t, c.accent, c.warning), child: child),
                  child: content,
                ),
              ),
      ),
    );
  }
}

/// Small paper pieces beside the icon, above the words at any text size.
class _Confetti extends CustomPainter {
  final double t;
  final Color first, second;
  const _Confetti(this.t, this.first, this.second);

  // Where each piece lands (share of the width, height in points) and how it is turned.
  static const _pieces = [
    (0.07, 30.0, 0.5), (0.17, 66.0, 1.2), (0.08, 96.0, 2.3), (0.25, 22.0, 2.8), (0.31, 82.0, 0.9),
    (0.93, 34.0, 2.1), (0.83, 62.0, 0.4), (0.92, 94.0, 1.6), (0.74, 20.0, 0.8), (0.68, 80.0, 2.5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, (x, y, turn)) in _pieces.indexed) {
      final paint = Paint()..color = (i.isEven ? first : second).withValues(alpha: 0.55 * t);
      canvas.save();
      canvas.translate(x * size.width, y - (1 - t) * (30 + 6.0 * (i % 5)));
      canvas.rotate(turn + (1 - t) * 3);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3, paint);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 10, height: 5), const Radius.circular(1.5)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t || old.first != first || old.second != second;
}
