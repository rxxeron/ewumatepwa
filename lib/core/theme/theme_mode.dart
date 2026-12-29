import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark, or the same as the phone. Kept on this phone only.
class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'appearance';
  static ThemeMode _saved = ThemeMode.system;

  /// Read before the first frame, so the app never flashes the other mode.
  static Future<void> load() async {
    try {
      final name = (await SharedPreferences.getInstance()).getString(_key);
      _saved = ThemeMode.values.asNameMap()[name] ?? ThemeMode.system;
    } catch (_) {
      _saved = ThemeMode.system;
    }
  }

  @override
  ThemeMode build() => _saved;

  Future<void> set(ThemeMode mode) async {
    state = _saved = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

extension ThemeModeLabel on ThemeMode {
  String get label => switch (this) {
        ThemeMode.system => 'Same as phone',
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
      };
}
