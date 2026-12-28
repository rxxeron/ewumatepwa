import 'package:supabase_flutter/supabase_flutter.dart';

/// Asks the server to rebuild the signed-in user's weekly grid; the new grid
/// arrives through sync. Sent with the user's own sign-in: the function refuses
/// a request for anyone else.
Future<void> requestWeeklyGrid(SupabaseClient client, String userId) =>
    client.functions.invoke('sync-schedule', body: {'user_id': userId});
