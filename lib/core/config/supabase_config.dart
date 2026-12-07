import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Build-time configuration.
///
/// Values come from `--dart-define-from-file=.env` (or `--dart-define=KEY=value`)
/// at build time and are compiled in. Only keys read here end up in the app.
/// The `.env` file itself is no longer bundled as an asset, so nothing else in
/// it ships to devices or to the web build.
class AppConfig {
  static const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _azureFunctionUrl = String.fromEnvironment('AZURE_FUNCTION_URL');
  static const String _googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const String _posthogApiKey = String.fromEnvironment('POSTHOG_API_KEY');
  static const String _posthogHost = String.fromEnvironment('POSTHOG_HOST');

  static String get getSupabaseUrl => _supabaseUrl;

  static String get getSupabaseAnonKey => _supabaseAnonKey;

  static String get getAzureFunctionUrl =>
      _azureFunctionUrl.isNotEmpty ? _azureFunctionUrl : 'https://ewumate-api-flex.azurewebsites.net';

  static String get getGoogleWebClientId => _googleWebClientId.isNotEmpty
      ? _googleWebClientId
      : '561956344734-ulqeqls9u4h1hmpec41l9lufk336a9ga.apps.googleusercontent.com';

  static String get getPosthogApiKey =>
      _posthogApiKey.isNotEmpty ? _posthogApiKey : 'phc_yyBXNRaiyqLStVyYB5xh69TpSZQL6R2YveZXNH4ntAiy';

  static String get getPosthogHost => _posthogHost.isNotEmpty ? _posthogHost : 'https://us.i.posthog.com';
}

class SupabaseConfig {
  static Future<void> initialize() async {
    final url = AppConfig.getSupabaseUrl;
    final anonKey = AppConfig.getSupabaseAnonKey;

    if (url.isEmpty || anonKey.isEmpty) {
      if (kDebugMode) {
        debugPrint('[SupabaseConfig] SUPABASE_URL or SUPABASE_ANON_KEY is empty. '
            'Build with --dart-define-from-file=.env');
      }
    }

    await Supabase.initialize(
      url: url,
      publishableKey: anonKey,
    );
  }
}
