import 'package:flutter/material.dart';

/// Single-controller staggered entrance for a list of children using GPU-composited
/// FadeTransition + SlideTransition + subtle ScaleTransition.
class EwuStaggeredColumn extends StatefulWidget {
  final List<Widget> children;
  final Duration totalDuration;
  final CrossAxisAlignment crossAxisAlignment;
  final double slideOffsetY;

  const EwuStaggeredColumn({
    super.key,
    required this.children,
    this.totalDuration = const Duration(milliseconds: 380),
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    this.slideOffsetY = 0.05,
  });

  @override
  State<EwuStaggeredColumn> createState() => _EwuStaggeredColumnState();
}

class _EwuStaggeredColumnState extends State<EwuStaggeredColumn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.totalDuration,
    )..forward();
  }

  /// One curve per child, kept across rebuilds (each listens to the controller).
  final List<CurvedAnimation> _curves = [];

  CurvedAnimation _curveFor(int index) {
    while (_curves.length <= index) {
      final start = (_curves.length * 0.08).clamp(0.0, 0.55);
      _curves.add(CurvedAnimation(
        parent: _controller,
        curve: Interval(start, (start + 0.45).clamp(0.0, 1.0), curve: Curves.easeOutCubic),
      ));
    }
    return _curves[index];
  }

  @override
  void dispose() {
    for (final c in _curves) {
      c.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) || widget.children.isEmpty) {
      return Column(
        crossAxisAlignment: widget.crossAxisAlignment,
        children: widget.children,
      );
    }

    final count = widget.children.length;
    return Column(
      crossAxisAlignment: widget.crossAxisAlignment,
      children: List.generate(count, (index) {
        final curve = _curveFor(index);

        return FadeTransition(
          opacity: curve,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(0, widget.slideOffsetY),
              end: Offset.zero,
            ).animate(curve),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.98, end: 1.0).animate(curve),
              child: widget.children[index],
            ),
          ),
        );
      }),
    );
  }
}

/// GPU-composited pulsing status dot for live classes and active indicators.
class EwuPulseDot extends StatefulWidget {
  final Color color;
  final double size;
  final bool animate;

  const EwuPulseDot({
    super.key,
    required this.color,
    this.size = 8.0,
    this.animate = true,
  });

  @override
  State<EwuPulseDot> createState() => _EwuPulseDotState();
}

class _EwuPulseDotState extends State<EwuPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.animate) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(EwuPulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (!widget.animate || reduce) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
      );
    }

    return SizedBox(
      width: widget.size * 1.8,
      height: widget.size * 1.8,
      child: Stack(
        alignment: Alignment.center,
        children: [
          FadeTransition(
            opacity: Tween<double>(begin: 0.45, end: 0.0).animate(
              CurvedAnimation(parent: _controller, curve: Curves.easeOut),
            ),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.9, end: 1.8).animate(
                CurvedAnimation(parent: _controller, curve: Curves.easeOut),
              ),
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                ),
              ),
            ),
          ),
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
            ),
          ),
        ],
      ),
    );
  }
}
