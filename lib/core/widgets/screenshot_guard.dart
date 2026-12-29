import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screenshot_guard_stub.dart' if (dart.library.js_interop) 'screenshot_guard_web.dart';

/// Protects sensitive screens on Android using FLAG_SECURE via
/// `com.rxxeron.ewumate/screen_protection`, plus app-switcher privacy blur
/// and disabled text selection when [enabled] is true.
class ScreenshotGuard extends StatefulWidget {
  const ScreenshotGuard({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<ScreenshotGuard> createState() => _ScreenshotGuardState();
}

class _ScreenshotGuardState extends State<ScreenshotGuard>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.rxxeron.ewumate/screen_protection');
  bool _shieldActive = false;
  bool _attached = false;
  late final ScreenshotGuardPlatform _browser = ScreenshotGuardPlatform(
    onPrivacyTriggered: () => _shield(widget.enabled),
    onFocusRestored: () => _shield(false),
  );

  void _shield(bool on) {
    if (mounted && _shieldActive != on) setState(() => _shieldActive = on);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setNativeSecure(widget.enabled);
  }

  @override
  void didUpdateWidget(covariant ScreenshotGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _setNativeSecure(widget.enabled);
      if (!widget.enabled && _shieldActive) {
        setState(() => _shieldActive = false);
      }
    }
  }

  Future<void> _setNativeSecure(bool enable) async {
    if (enable != _attached) {
      _attached = enable;
      enable ? _browser.attach() : _browser.detach();
    }
    try {
      await _channel.invokeMethod(enable ? 'enableSecure' : 'disableSecure');
    } catch (_) {
      // Ignore on platforms without the native handler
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
    _setNativeSecure(false);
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
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Screenshots and background previews are disabled on this screen.\nTap to resume.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 13,
                            decoration: TextDecoration.none,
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
