import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

/// Dedicated Azure Function client for EWUMate Advising & Auto-Sniper.
class AdvisingSniperService {
  final String _baseUrl;

  AdvisingSniperService()
      : _baseUrl = AppConfig.getAzureFunctionUrl.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> get _headers {
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Logs into EWU Portal via dedicated Azure Function, pulls profile & live courses.
  Future<Map<String, dynamic>> loginAndFetchPortal({
    required String studentId,
    required String password,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/advising/login');
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'student_id': studentId.trim(),
            'password': password.trim(),
          }),
        )
        .timeout(const Duration(seconds: 35));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || data['success'] != true) {
      throw Exception(
        data['message'] ?? data['error'] ?? 'Portal login failed. Check Student ID & Password.',
      );
    }

    return {
      'success': true,
      'profile': data['profile'] ?? {},
      'courses': data['courses'] ?? [],
      'message': data['message'] ?? 'Connected to EWU Portal',
    };
  }

  /// Saves student credentials, advising start time, preferences, and combinations to Supabase via Azure Function.
  Future<Map<String, dynamic>> saveSniperConfig({
    required String studentId,
    required String password,
    required Map<String, List<Map<String, dynamic>>> coursePreferences,
    required List<Map<String, dynamic>> combinations,
    String? scheduledTime,
    double? creditsCompleted,
    bool antiBotStealth = true,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/advising/save');
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'student_id': studentId.trim(),
            'password': password.trim(),
            'course_preferences': coursePreferences,
            'combinations': combinations,
            'scheduled_time': scheduledTime,
            'credits_completed': creditsCompleted,
            'anti_bot_stealth': antiBotStealth,
          }),
        )
        .timeout(const Duration(seconds: 25));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(data['error'] ?? data['detail'] ?? 'Failed to save sniper configuration.');
    }
    return data;
  }

  /// Loads the user's saved sniper config, credentials, advising start time, and job state from DB.
  Future<Map<String, dynamic>> loadSniperConfig({String? studentId}) async {
    final query = studentId != null && studentId.trim().isNotEmpty
        ? '?student_id=${Uri.encodeComponent(studentId.trim())}'
        : '';
    final uri = Uri.parse('$_baseUrl/api/advising/load$query');
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to load saved configuration (${res.statusCode})');
  }

  /// Arms the automated sniper for the user's advising start time and stores it in DB.
  Future<Map<String, dynamic>> armTieredSniper({
    required String studentId,
    required String password,
    required Map<String, List<Map<String, dynamic>>> coursePreferences,
    required List<Map<String, dynamic>> combinations,
    String? scheduledTime,
    double? creditsCompleted,
    bool antiBotStealth = true,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/advising/arm_tiered');
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'student_id': studentId.trim(),
            'password': password.trim(),
            'course_preferences': coursePreferences,
            'combinations': combinations,
            'scheduled_time': scheduledTime,
            'credits_completed': creditsCompleted,
            'anti_bot_stealth': antiBotStealth,
          }),
        )
        .timeout(const Duration(seconds: 25));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(data['error'] ?? data['detail'] ?? 'Failed to arm auto-advising.');
    }
    return data;
  }

  /// Immediately starts advising manually without waiting for the scheduled time.
  Future<Map<String, dynamic>> startManualAdvising({
    required String studentId,
    required String password,
    required Map<String, List<Map<String, dynamic>>> coursePreferences,
    required List<Map<String, dynamic>> combinations,
    String? scheduledTime,
    double? creditsCompleted,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/advising/start_now');
    final res = await http
        .post(
          uri,
          headers: _headers,
          body: jsonEncode({
            'student_id': studentId.trim(),
            'password': password.trim(),
            'course_preferences': coursePreferences,
            'combinations': combinations,
            'scheduled_time': scheduledTime,
            'credits_completed': creditsCompleted,
            'anti_bot_stealth': false,
          }),
        )
        .timeout(const Duration(seconds: 25));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(data['error'] ?? data['detail'] ?? 'Failed to start manual advising.');
    }
    return data;
  }

  /// Polls live sniper job status, active tier, enrolled courses, and logs.
  Future<Map<String, dynamic>> getJobStatus(String jobId) async {
    final uri = Uri.parse('$_baseUrl/api/advising/status/$jobId');
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to get status: ${res.statusCode}');
  }

  /// Cancels an armed or running sniper job.
  Future<Map<String, dynamic>> cancelJob(String jobId) async {
    final uri = Uri.parse('$_baseUrl/api/advising/cancel/$jobId');
    final res = await http.post(uri, headers: _headers).timeout(const Duration(seconds: 15));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to cancel job: ${res.statusCode}');
  }
}

final advisingSniperServiceProvider = Provider<AdvisingSniperService>((ref) {
  return AdvisingSniperService();
});
