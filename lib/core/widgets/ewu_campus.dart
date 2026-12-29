import 'package:flutter/material.dart';
import '../theme/ewu_theme_extension.dart';
import '../theme/ewu_tokens.dart';

/// The EWU campus in 3D: its floors stack up, it makes one full turn, and it
/// starts again. The clock picks the picture (day from 6 AM to 6 PM), not light
/// or dark mode. Phones set to reduce motion get a still picture.
class EwuCampus extends StatelessWidget {
  final double width;

  /// Tapping it opens the building large. Off for loading pictures, which go
  /// away by themselves.
  final bool expandable;
  const EwuCampus({super.key, this.width = 230, this.expandable = false});

  static bool isDay(DateTime now) => now.hour >= 6 && now.hour < 18;

  static String assetFor({required DateTime now, required double width, required bool still}) {
    final time = isDay(now) ? 'day' : 'night';
    if (still) return 'assets/campus/campus-still-$time.webp';
    return 'assets/campus/campus-live-${width <= 100 ? 'small-' : ''}$time.webp';
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final picture = RepaintBoundary(
      child: Image.asset(
        assetFor(now: DateTime.now(), width: width, still: still),
        width: width,
        height: width * 323 / 480,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => SizedBox(width: width, height: width * 323 / 480),
      ),
    );
    if (!expandable) return picture;
    return Semantics(
      button: true,
      label: 'EWU campus, open large',
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _open(context), child: picture),
    );
  }

  /// The building grows out of the place that was tapped; any tap closes it.
  void _open(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    final screen = MediaQuery.sizeOf(context);
    final from = box.localToGlobal(box.size.center(Offset.zero));
    final origin = Alignment(from.dx / screen.width * 2 - 1, from.dy / screen.height * 2 - 1);
    final quick = MediaQuery.disableAnimationsOf(context);
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close the building',
      barrierColor: Colors.transparent,
      transitionDuration: Duration(milliseconds: quick ? 0 : 320),
      pageBuilder: (_, __, ___) => const _LargeCampus(),
      transitionBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(scale: Tween(begin: 0.2, end: 1.0).animate(curved), alignment: origin, child: child),
        );
      },
    );
  }
}

class _LargeCampus extends StatelessWidget {
  const _LargeCampus();

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final size = MediaQuery.sizeOf(context);
    // As wide as the phone, unless it is on its side.
    final width = size.width < size.height ? size.width : size.height * 0.62 * 480 / 323;
    return Semantics(
      button: true,
      label: 'East West University campus. Tap to close',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(),
        child: Material(
          color: c.bg,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EwuCampus(width: width.clamp(120, 640)),
                    const SizedBox(height: EwuSpace.lg),
                    Text('East West University', textAlign: TextAlign.center, style: EwuText.title(c.textPrimary)),
                    const SizedBox(height: EwuSpace.xxs),
                    Text('Tap anywhere to close', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A page or panel that is still loading.
class EwuLoading extends StatelessWidget {
  final String? label;
  final double width;
  const EwuLoading({super.key, this.label, this.width = 200});

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          label: label ?? 'Loading',
          child: LayoutBuilder(
            builder: (context, box) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // A short panel gets a small building instead of an overflow.
                EwuCampus(width: box.maxHeight < 190 ? (box.maxHeight * 0.9).clamp(40, width) : width),
                if (label != null) ...[
                  const SizedBox(height: EwuSpace.sm),
                  ExcludeSemantics(
                    child: Text(
                      label!,
                      textAlign: TextAlign.center,
                      style: EwuText.headline(context.ewuColors.textPrimary),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}

/// Pull down to refresh, with the building in place of the spinner.
class EwuRefresh extends StatefulWidget {
  final RefreshCallback onRefresh;
  final Widget child;
  const EwuRefresh({super.key, required this.onRefresh, required this.child});

  @override
  State<EwuRefresh> createState() => _EwuRefreshState();
}

class _EwuRefreshState extends State<EwuRefresh> {
  bool _showing = false;

  void _onStatus(RefreshIndicatorStatus? status) {
    final showing = switch (status) {
      RefreshIndicatorStatus.armed ||
      RefreshIndicatorStatus.snap ||
      RefreshIndicatorStatus.refresh =>
        true,
      _ => false,
    };
    if (showing != _showing && mounted) setState(() => _showing = showing);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final quick = MediaQuery.disableAnimationsOf(context);
    // Clipped, so the panel slides out from the top of the list and not over the title.
    return ClipRect(
      child: Stack(
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: _onStatus,
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedSlide(
              offset: Offset(0, _showing ? 0 : -1.2),
              duration: Duration(milliseconds: quick ? 0 : 220),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: _showing ? 1 : 0,
                duration: Duration(milliseconds: quick ? 0 : 220),
                child: Center(
                child: Container(
                  margin: const EdgeInsets.only(top: EwuSpace.xs),
                  padding: const EdgeInsets.fromLTRB(EwuSpace.md, EwuSpace.xs, EwuSpace.md, EwuSpace.xs),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(EwuRadius.card),
                    boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 16, offset: const Offset(0, 4))],
                  ),
                  // Not built while hidden: no point decoding frames nobody sees.
                  child: _showing
                      ? Semantics(label: 'Refreshing', child: const EwuCampus(width: 96))
                      : const SizedBox(width: 96, height: 65),
                ),
                ),
              ),
            ),
          ),
        ),
      ],
      ),
    );
  }
}
