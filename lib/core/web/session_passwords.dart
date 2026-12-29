/// Portal passwords typed on the website. A browser has no safe place for a
/// password, so they stay in memory only: a reload or sign-out forgets them.
class SessionPasswords {
  SessionPasswords._();
  static final _byKey = <String, String>{};

  static String? read(String key) => _byKey[key];
  static void write(String key, String password) => _byKey[key] = password;
  static void remove(String key) => _byKey.remove(key);
  static void clear() => _byKey.clear();
}
