import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/data/data_providers.dart';
import '../../../core/data/db/app_database.dart';
import 'tutorial_model.dart';
import '../../../core/data/repos/local_queries.dart';

final tutorialsRepositoryProvider = Provider<TutorialsRepository>(
  (ref) => TutorialsRepository(ref.watch(appDatabaseProvider)),
);

/// Tutorials from the local database (scope `reference`); network only before the first sync.
class TutorialsRepository {
  final AppDatabase _db;
  TutorialsRepository(this._db);

  Future<List<Tutorial>> fetchAll() async {
    final rows = await LocalQueries(_db).rowsOrServer(
      'tutorials',
      scope: 'reference',
      where: (r) => r['is_active'] == true,
      server: () => Supabase.instance.client.from('tutorials').select().eq('is_active', true),
    );
    rows.sort((a, b) => ((a['display_order'] as num?) ?? 0).compareTo((b['display_order'] as num?) ?? 0));
    return rows.map(Tutorial.fromMap).toList();
  }
}
