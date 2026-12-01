import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';

import 'screenshot_guard_stub.dart'
    if (dart.library.js_interop) 'screenshot_guard_web.dart';

/// Wraps sensitive screens with anti-screenshot, anti-print, context-menu lock,
/// blur-on-unfocus privacy shield, and a subtle diagonal watermark.
class ScreenshotGuard extends StatefulWidget {
  const ScreenshotGuard({
    super.key,
    required this.child,
    this.watermarkText = 'EWUMate Protected',
    this.enabled = true,
  });

  final Widget child;
  final String watermarkText;
  final bool enabled;

  @override
  State<ScreenshotGuard> createState() => _ScreenshotGuardState();
}

class _ScreenshotGuardState extends State<ScreenshotGuard>
    with WidgetsBindingObserver {
  late final ScreenshotGuardPlatform _platform;
  bool _shieldActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _platform = ScreenshotGuardPlatform(
      onPrivacyTriggered: () {
        if (mounted && widget.enabled && !_shieldActive) {
          setState(() => _shieldActive = true);
        }
      },
      onFocusRestored: () {
        if (mounted && _shieldActive) {
          setState(() => _shieldActive = false);
        }
      },
    );
    if (widget.enabled) {
      _platform.attach();
    }
  }

  @override
  void didUpdateWidget(covariant ScreenshotGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      if (widget.enabled) {
        _platform.attach();
      } else {
        _platform.detach();
        if (_shieldActive) {
          setState(() => _shieldActive = false);
        }
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enabled) return;
    final shouldHide = state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden;
    if (mounted && _shieldActive != shouldHide) {
      setState(() => _shieldActive = shouldHide);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _platform.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    return SelectionContainer.disabled(
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          IgnorePointer(
            child: _DiagonalWatermark(text: widget.watermarkText),
          ),
          if (_shieldActive)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _shieldActive = false),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.88),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.shield_rounded,
                          color: Colors.amberAccent,
                          size: 48,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Screen Protected',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Screenshots and background previews are disabled on this screen.\nTap to resume.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 13,
                          ),
                        ),
                      ],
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

class _DiagonalWatermark extends StatelessWidget {
  const _DiagonalWatermark({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (constraints.maxWidth / 220).ceil().clamp(2, 6);
        final rows = (constraints.maxHeight / 140).ceil().clamp(3, 10);
        return ClipRect(
          child: OverflowBox(
            maxWidth: constraints.maxWidth * 1.4,
            maxHeight: constraints.maxHeight * 1.4,
            child: Transform.rotate(
              angle: -math.pi / 7,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(
                  rows,
                  (_) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(
                      cols,
                      (_) => Text(
                        text,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                          decoration: TextDecoration.none,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.055),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
