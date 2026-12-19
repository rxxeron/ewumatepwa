// Guard for audit item E7: code must not query a locally synced table on the
// server directly. Read it through the local database (repositories, or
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
  'lib/core/repositories/active_semester_repository.dart|active_semester': 1,
  'lib/core/repositories/course_repository.dart|course_metadata': 1,
  'lib/core/repositories/course_repository.dart|courses_*': 1,
  'lib/core/repositories/faculty_repository.dart|courses_*': 1,
  // office hours: approved-hours fallback, the user's own submissions (any status;
  // the faculty scope may hold only approved rows) and the submission insert.
  'lib/core/repositories/office_hours_repository.dart|faculty_office_hours': 3,
  'lib/core/repositories/progress_repository.dart|programs': 1,
  'lib/core/repositories/schedule_repository.dart|enrollments': 1,

  // profile_repository: first-sign-in fallback read + server-managed app_version update.
  'lib/core/repositories/profile_repository.dart|profiles': 2,

  // Sign-in / registration: the profile must exist on the server before anything syncs.
  'lib/core/repositories/auth_repository.dart|profiles': 3,
  'lib/features/auth/register_screen.dart|profiles': 2,

  // Writes the outbox cannot express (onConflict on non-key columns, multi-row
  // match deletes) or that the flow needs confirmed online; reads that decide them.
  'lib/core/repositories/faculty_reviews_repository.dart|faculty_reviews': 3,
  'lib/core/repositories/schedule_repository.dart|user_drafts': 3,
  'lib/features/results/presentation/grade_entry_screen.dart|enrollments': 1,

  // Online-only onboarding and portal import: server reads that decide server writes.
  'lib/features/onboarding/onboarding_repository.dart|completed_courses': 5,
  'lib/features/onboarding/onboarding_repository.dart|enrollments': 5,
  'lib/features/onboarding/onboarding_repository.dart|profiles': 6,
  'lib/features/onboarding/onboarding_repository.dart|semester_course_marks': 2,
  'lib/features/services/repositories/portal_sync_repository.dart|completed_courses': 2,
  'lib/features/services/repositories/portal_sync_repository.dart|courses_*': 1,
  'lib/features/services/repositories/portal_sync_repository.dart|enrollments': 4,
  'lib/features/services/repositories/portal_sync_repository.dart|profiles': 2,
  'lib/features/services/repositories/portal_sync_repository.dart|semester_course_marks': 2,
  'lib/features/services/repositories/portal_sync_repository.dart|user_semester_states': 1,

  // PWA only: files with no importer (deleted from the app as unreachable).
  'lib/core/widgets/portal_sync_modal.dart|profiles': 1,
  'lib/core/widgets/portal_sync_modal.dart|completed_courses': 2,
  'lib/core/widgets/portal_sync_modal.dart|enrollments': 2,
  'lib/features/onboarding/presentation/onboarding_screen.dart|programs': 1,
  'lib/features/dashboard/widgets/pre_course_assessment_dialog.dart|app_config': 1,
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

void main() {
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
    // An allowance larger than the file's real count would let a new direct
    // read slip in unnoticed, so it must match exactly.
    _allowed.forEach((key, allowed) {
      final used = counts[key]?.length ?? 0;
      if (used < allowed) {
        problems.add('$key: allowlisted for $allowed direct .from() but only $used found. '
            'Lower or remove the allowance.');
      }
    });
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
