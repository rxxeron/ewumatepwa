import '../db/app_database.dart';
import '../sync/scope_catalog.dart';

/// Local-first reads for code that used to query a synced table on the server.
///
/// Once the table's scope has completed its first pull (`sync_scopes.cursor`
/// set) the local database is the answer. Until then (new install, or a
/// semester this device does not keep) [server] runs: the same query the code
/// made before. If that read fails and matching rows are already stored
/// locally, those are returned; otherwise the error is rethrown as before.
class LocalFirst {
  final AppDatabase db;

  /// Needed for the user's own tables (scope `user:<uid>`).
  final String? userId;

  LocalFirst(this.db, {this.userId});

  Future<bool> scopeSynced(String scope) async {
    final state = await (db.select(db.syncScopes)..where((t) => t.scope.equals(scope))).getSingleOrNull();
    return state?.cursor != null;
  }

  Future<bool> _synced(String table) async {
    final scope = ScopeCatalog.scopeOf(table, userId: userId);
    return scope != null && await scopeSynced(scope);
  }

  Future<List<Map<String, dynamic>>> _local(
    String table,
    String? semester,
    bool Function(Map<String, dynamic> r)? where,
    int Function(Map<String, dynamic> a, Map<String, dynamic> b)? compare,
    int? limit,
  ) async {
    final all = await db.getRows(table, semester: semester == null ? null : normSemester(semester));
    final out = where == null ? all : all.where(where).toList();
    if (compare != null) out.sort(compare);
    return limit == null || out.length <= limit ? out : out.take(limit).toList();
  }

  /// Rows of local [table] (optionally one [semester]) matching [where], in
  /// [compare] order, at most [limit]; [server] while the scope is unsynced.
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    required Future<List<Map<String, dynamic>>> Function() server,
    String? semester,
    bool Function(Map<String, dynamic> r)? where,
    int Function(Map<String, dynamic> a, Map<String, dynamic> b)? compare,
    int? limit,
  }) async {
    if (await _synced(table)) return _local(table, semester, where, compare, limit);
    try {
      return await server();
    } catch (_) {
      final local = await _local(table, semester, where, compare, limit);
      if (local.isNotEmpty) return local;
      rethrow;
    }
  }

  /// First local row of [table] matching [where] (in [compare] order) once the
  /// scope has synced (null when there is none). Before that, [server]; if the
  /// server read fails, a matching local row (e.g. from a local write) or the error.
  Future<Map<String, dynamic>?> row(
    String table, {
    required Future<Map<String, dynamic>?> Function() server,
    String? semester,
    bool Function(Map<String, dynamic> r)? where,
    int Function(Map<String, dynamic> a, Map<String, dynamic> b)? compare,
  }) async {
    if (await _synced(table)) return (await _local(table, semester, where, compare, null)).firstOrNull;
    try {
      return await server();
    } catch (_) {
      final local = (await _local(table, semester, where, compare, null)).firstOrNull;
      if (local != null) return local;
      rethrow;
    }
  }
}

/// Row comparison like PostgREST's `.order(column, ascending: ...)`: numbers
/// numerically, anything else as text (ISO timestamps sort correctly as text);
/// nulls last ascending and first descending, as in Postgres.
int Function(Map<String, dynamic>, Map<String, dynamic>) rowOrder(String column, {bool ascending = true}) =>
    (a, b) {
      final x = a[column], y = b[column];
      if (x == null || y == null) {
        if (x == y) return 0;
        return (x == null ? 1 : -1) * (ascending ? 1 : -1);
      }
      final c = x is num && y is num ? x.compareTo(y) : '$x'.compareTo('$y');
      return ascending ? c : -c;
    };
