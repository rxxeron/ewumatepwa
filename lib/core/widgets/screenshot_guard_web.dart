import 'dart:js_interop';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Web implementation of screenshot, print, context-menu, and blur/visibility protection.
class ScreenshotGuardPlatform {
  ScreenshotGuardPlatform({
    required this.onPrivacyTriggered,
    required this.onFocusRestored,
  });

  final VoidCallback onPrivacyTriggered;
  final VoidCallback onFocusRestored;

  JSFunction? _blurListener;
  JSFunction? _focusListener;
  JSFunction? _visibilityListener;
  JSFunction? _keyDownListener;
  JSFunction? _keyUpListener;
  JSFunction? _contextMenuListener;
  web.HTMLStyleElement? _printStyle;

  void attach() {
    _blurListener = ((web.Event _) {
      onPrivacyTriggered();
    }).toJS;
    _focusListener = ((web.Event _) {
      onFocusRestored();
    }).toJS;
    _visibilityListener = ((web.Event _) {
      if (web.document.hidden) {
        onPrivacyTriggered();
      } else {
        onFocusRestored();
      }
    }).toJS;

    void handleKey(web.KeyboardEvent e) {
      final key = e.key.toLowerCase();
      final isScreenshotCombo = key == 'printscreen' ||
          ((e.ctrlKey || e.metaKey) && e.shiftKey && key == 's') ||
          ((e.ctrlKey || e.metaKey) && key == 'p');
      if (isScreenshotCombo) {
        e.preventDefault();
        onPrivacyTriggered();
      }
    }

    _keyDownListener = handleKey.toJS;
    _keyUpListener = handleKey.toJS;
    _contextMenuListener = ((web.Event e) {
      e.preventDefault();
    }).toJS;

    web.window.addEventListener('blur', _blurListener);
    web.window.addEventListener('focus', _focusListener);
    web.document.addEventListener('visibilitychange', _visibilityListener);
    web.window.addEventListener('keydown', _keyDownListener);
    web.window.addEventListener('keyup', _keyUpListener);
    web.document.addEventListener('contextmenu', _contextMenuListener);

    final style = web.document.createElement('style') as web.HTMLStyleElement;
    style.id = 'ewumate-screenshot-guard-style';
    style.textContent = '''
      @media print {
        body { display: none !important; }
      }
      body {
        -webkit-user-select: none;
        user-select: none;
      }
    ''';
    web.document.head?.appendChild(style);
    _printStyle = style;
  }

  void detach() {
    if (_blurListener != null) {
      web.window.removeEventListener('blur', _blurListener);
    }
    if (_focusListener != null) {
      web.window.removeEventListener('focus', _focusListener);
    }
    if (_visibilityListener != null) {
      web.document.removeEventListener('visibilitychange', _visibilityListener);
    }
    if (_keyDownListener != null) {
      web.window.removeEventListener('keydown', _keyDownListener);
    }
    if (_keyUpListener != null) {
      web.window.removeEventListener('keyup', _keyUpListener);
    }
    if (_contextMenuListener != null) {
      web.document.removeEventListener('contextmenu', _contextMenuListener);
    }
    _printStyle?.remove();
    _printStyle = null;
  }
}
