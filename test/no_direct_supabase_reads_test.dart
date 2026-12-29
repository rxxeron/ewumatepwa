// Guards for audit item E7.
//
// 1. Feature code calls Supabase (tables, storage, RPCs, functions) only from
//    a repository in the feature's data/ folder.
// 2. No code queries a locally synced table on the server directly. Read it through the local database (repositories, or
// LocalFirst in lib/core/data/repos/local_first.dart, whose `server:` fallback
// runs only until the table's scope has synced).
//
// A `.from('<table>')` on a synced table is allowed when it is the `server:`
// fallback of a LocalFirst read, or when it is listed in [_allowed] below with
// the most such calls the file may hold. Tables given as variables
// (`.from(table)`) cannot be checked here.
import 'dart:io';

import 'package:ewumate/core/data/sync/scope_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// 'path|table' -> how many direct calls the file may make. `courses_*` stands
/// for the per-semester `courses_<sem>` tables.
const _allowed = <String, int>{
  // Accepted fallbacks: local read first, server only before the first sync.
  'lib/core/providers/feature_flag_provider.dart|screen_locks': 1,
  'lib/core/repositories/course_repository.dart|course_metadata': 1,
  'lib/core/repositories/course_repository.dart|courses_*': 1,
  'lib/core/repositories/faculty_repository.dart|courses_*': 1,
  'lib/core/repositories/faculty_repository.dart|faculty_master': 1,
  // office hours: approved-hours fallback, the user's own submissions (any status;
  // the faculty scope may hold only approved rows) and the submission insert.
  'lib/core/repositories/office_hours_repository.dart|faculty_office_hours': 3,
  'lib/core/repositories/progress_repository.dart|programs': 1,
  'lib/core/repositories/scholarship_repository.dart|scholarship_policies': 1,

  // profile_repository: first-sign-in fallback read.
  'lib/core/repositories/profile_repository.dart|profiles': 1,

  // Sign-in: the profile must exist on the server before anything syncs.
  'lib/core/repositories/auth_repository.dart|profiles': 3,

  // Writes the outbox cannot express (onConflict on non-key columns, multi-row
  // match deletes) or that the flow needs confirmed online; reads that decide them.
  'lib/core/repositories/faculty_reviews_repository.dart|faculty_reviews': 3,
};

Set<String> _syncedTables() => {
      for (final list in [
        ScopeCatalog.userTables,
        ScopeCatalog.notifTables,
        ScopeCatalog.metaTables,
        ScopeCatalog.referenceTables,
        ScopeCatalog.lockTables,
        ScopeCatalog.facultyTables,
        ScopeCatalog.reviewTables,
      ])
        for (final t in list) t.server,
    };

/// Supabase data access: a table/bucket call, an RPC, an Edge Function or a channel.
final _dataCall = RegExp(
  r'''\.from\(\s*['"]|\.from\(\s*(table|tableName|widget\.tableName)\b|\.storage\b|\.rpc\(|functions\.invoke|\.channel\(''',
);

void main() {
  test('feature code reaches Supabase only from a data/ repository', () {
    final offenders = <String>[];
    for (final file in Directory('lib/features').listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') || path.endsWith('.g.dart') || path.contains('/data/')) continue;
      final src = file.readAsStringSync();
      for (final m in _dataCall.allMatches(src)) {
        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        offenders.add('$path:$line  ${m.group(0)}');
      }
    }
    expect(offenders, isEmpty,
        reason: "Screens, widgets and providers must go through a repository in the feature's data/ folder "
            '(or a core repository):\n${offenders.join('\n')}');
  });

  test('no direct Supabase reads of locally synced tables', () {
    final synced = _syncedTables();
    final call = RegExp(r"(storage\s*)?\.from\(\s*'([^'$]*)(\$?)");
    final counts = <String, List<String>>{};

    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'));
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      if (path.startsWith('lib/core/data/sync/')) continue; // the sync engine and outbox themselves
      final src = file.readAsStringSync();
      for (final m in call.allMatches(src)) {
        if (m.group(1) != null) continue; // Storage bucket, not a table
        var table = m.group(2)!;
        if (m.group(3)!.isNotEmpty) {
          if (table != 'courses_' && table != 'calendar_') continue;
          table = '$table*';
        } else if (!synced.contains(table)) {
          continue;
        }
        // The `server:` fallback of a LocalFirst read.
        final back = src.substring(m.start < 200 ? 0 : m.start - 200, m.start);
        if (back.substring(back.lastIndexOf(';') + 1).contains('server: (')) continue;

        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        counts.putIfAbsent('$path|$table', () => []).add('$path:$line');
      }
    }

    final problems = <String>[];
    counts.forEach((key, sites) {
      final allowed = _allowed[key] ?? 0;
      if (sites.length > allowed) {
        problems.add('${sites.join(', ')}: ${sites.length} direct .from() on a synced table, '
            '$allowed allowed. Read it locally (see LocalFirst) or add it to the allowlist with a reason.');
      }
    });
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
