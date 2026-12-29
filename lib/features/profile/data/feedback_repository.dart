import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_provider.dart';

final feedbackRepositoryProvider = Provider<FeedbackRepository>(
  (ref) => FeedbackRepository(ref.watch(supabaseClientProvider)),
);

/// The user's feedback threads (`feedbacks` + `feedback_comments`, server only).
class FeedbackRepository {
  final SupabaseClient _client;
  FeedbackRepository(this._client);

  String _uid() => _client.auth.currentUser?.id ?? (throw Exception('Not authenticated'));

  /// Newest first, each with its comments oldest first.
  Future<List<Map<String, dynamic>>> myFeedbacks() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return [];
    final res = await _client
        .from('feedbacks')
        .select('*, feedback_comments(*)')
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    final list = List<Map<String, dynamic>>.from(res);
    for (final fb in list) {
      final comments = fb['feedback_comments'];
      if (comments is List) {
        comments.sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
      }
    }
    return list;
  }

  Future<void> send(String message) => _client
      .from('feedbacks')
      .insert({'user_id': _uid(), 'message': message}).timeout(const Duration(seconds: 15));

  Future<void> reply(String feedbackId, String comment) => _client.from('feedback_comments').insert({
        'feedback_id': feedbackId,
        'user_id': _uid(),
        'comment': comment,
        'is_admin': false,
      });
}
