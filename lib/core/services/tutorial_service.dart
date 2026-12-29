import 'package:shared_preferences/shared_preferences.dart';

class TutorialService {
  static const String _prefix = 'tutorial_';

  Future<bool> hasSeen(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_prefix$key') ?? false;
  }

  /// The welcome tour was shown since the app was opened: that is enough
  /// explaining for one visit, so page tips and pop-ups wait for the next one.
  static bool touredThisSession = false;

  Future<void> markAsSeen(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_prefix$key', true);
  }

  Future<bool> hasCompletedWelcomeTour() async {
    return hasSeen('welcome_tour_v1');
  }
}

