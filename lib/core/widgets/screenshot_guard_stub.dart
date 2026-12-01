import 'package:flutter/widgets.dart';

/// Platform hook for screenshot/print/context-menu protection.
class ScreenshotGuardPlatform {
  ScreenshotGuardPlatform({
    required VoidCallback onPrivacyTriggered,
    required VoidCallback onFocusRestored,
  });

  void attach() {}
  void detach() {}
}
