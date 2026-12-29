// Non-web implementation of pwa_bridge.dart: every call is a no-op.

bool pwaIsInstallable() => false;
bool pwaIsStandalone() => false;
bool pwaIsIOS() => false;
bool pwaIsBypassed() => false;
void pwaSetBypassed() {}
Future<bool> pwaTriggerInstall() async => false;
void pwaOnInstallable(void Function() callback) {}
void pwaOnInstalled(void Function() callback) {}

bool swUpdatePending() => false;
void swOnUpdate(void Function() callback) {}
void swApplyUpdate() {}

void configureUrlStrategy() {}
