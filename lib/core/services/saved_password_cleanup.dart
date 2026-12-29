import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where Advising keeps the student's plan in the browser.
const advisingPlanKey = 'ewumate_advising_sniper_offline_v3';

/// Earlier versions kept the EWU portal password as plain text in the browser.
/// Nothing writes it any more; this removes what is still there.
Future<void> removeSavedPortalPasswords() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    for (final key in ['portal_local_saved_password', 'portal_local_saved_id', 'portal_remember_credentials']) {
      await prefs.remove(key);
    }
    final raw = prefs.getString(advisingPlanKey);
    if (raw == null) return;
    Object? plan;
    try {
      plan = jsonDecode(raw);
    } catch (_) {}
    if (plan is! Map) {
      // Unreadable, so it is no use as a plan and may still hold the password.
      await prefs.remove(advisingPlanKey);
    } else if (plan.containsKey('password')) {
      await prefs.setString(advisingPlanKey, jsonEncode({...plan}..remove('password')));
    }
  } catch (e) {
    if (kDebugMode) debugPrint('[Boot] Saved passwords not removed: $e');
  }
}
