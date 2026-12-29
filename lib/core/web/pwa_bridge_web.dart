// Web implementation of pwa_bridge.dart. The window.* functions live in
// web/index.html; each call is guarded so a missing helper never breaks boot.
import 'dart:js_interop';

// ignore: depend_on_referenced_packages
import 'package:flutter_web_plugins/url_strategy.dart';

@JS('window.isPWAInstallable')
external JSBoolean _isPWAInstallable();

@JS('window.isPWAStandalone')
external JSBoolean _isPWAStandalone();

@JS('window.isIOSDevice')
external JSBoolean _isIOSDevice();

@JS('window.isRxxeronBypassed')
external JSBoolean _isRxxeronBypassed();

@JS('window.setRxxeronBypassed')
external void _setRxxeronBypassed();

@JS('window.triggerPWAInstall')
external JSPromise<JSBoolean> _triggerPWAInstall();

@JS('window.onAppInstallableCallback')
external set _onAppInstallableCallback(JSFunction? callback);

@JS('window.onAppInstalledCallback')
external set _onAppInstalledCallback(JSFunction? callback);

@JS('window.applyServiceWorkerUpdate')
external void _applyServiceWorkerUpdate();

@JS('window._swUpdatePending')
external JSBoolean? get _swUpdatePending;

@JS('window.onServiceWorkerUpdateCallback')
external set _onServiceWorkerUpdateCallback(JSFunction? callback);

bool _safe(bool Function() read) {
  try {
    return read();
  } catch (_) {
    return false;
  }
}

bool pwaIsInstallable() => _safe(() => _isPWAInstallable().toDart);
bool pwaIsStandalone() => _safe(() => _isPWAStandalone().toDart);
bool pwaIsIOS() => _safe(() => _isIOSDevice().toDart);
bool pwaIsBypassed() => _safe(() => _isRxxeronBypassed().toDart);

void pwaSetBypassed() {
  try {
    _setRxxeronBypassed();
  } catch (_) {}
}

Future<bool> pwaTriggerInstall() async {
  try {
    return (await _triggerPWAInstall().toDart).toDart;
  } catch (_) {
    return false;
  }
}

void pwaOnInstallable(void Function() callback) {
  try {
    _onAppInstallableCallback = callback.toJS;
  } catch (_) {}
}

void pwaOnInstalled(void Function() callback) {
  try {
    _onAppInstalledCallback = callback.toJS;
  } catch (_) {}
}

bool swUpdatePending() => _safe(() => _swUpdatePending?.toDart == true);

void swOnUpdate(void Function() callback) {
  try {
    _onServiceWorkerUpdateCallback = callback.toJS;
  } catch (_) {}
}

void swApplyUpdate() {
  try {
    _applyServiceWorkerUpdate();
  } catch (_) {}
}

void configureUrlStrategy() => usePathUrlStrategy();
