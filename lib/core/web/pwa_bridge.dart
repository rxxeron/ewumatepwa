/// Bridges to the browser-side helpers defined in web/index.html (install
/// prompt, standalone and iOS detection, service-worker updates) and to the
/// URL strategy. On Android/iOS every call is a harmless no-op, so callers
/// need no kIsWeb checks to compile; they still use kIsWeb to skip web-only UI.
library;

export 'pwa_bridge_stub.dart' if (dart.library.js_interop) 'pwa_bridge_web.dart';
