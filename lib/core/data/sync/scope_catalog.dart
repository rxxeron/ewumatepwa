/// Client mirror of the server's `sync.table_map` (backend/supabase/sync_v2/001_core_up.sql).
/// Keep the two in step: a table the server syncs but the client does not list is
/// simply never pulled.
library;

enum PullStyle {
  /// Rows written since the cursor, plus tombstones.
  delta,

  /// Whole table every time it changes (small tables / tables rebuilt server-side).
  full,
}

class ScopeTable {
  /// Server table name.
  final String server;

  /// Local table name in `synced_rows.tbl` (differs only when one server table is in two scopes).
  final String local;
  final List<String> pk;
  final PullStyle style;

  const ScopeTable(this.server, {String? local, this.pk = const ['id'], this.style = PullStyle.delta})
      : local = local ?? server;

  /// Same format as the server's sync.pk_expr(): single column as text, composite joined by '|'.
  String rowIdOf(Map<String, dynamic> row) =>
      pk.length == 1 ? '${row[pk.first]}' : pk.map((c) => '${row[c] ?? ''}').join('|');
}

/// Canonical semester key used everywhere locally: lowercase, no spaces/dashes/underscores,
/// name before year ("Fall 2026", "FALL_2026", "2026-fall" -> "fall2026").
/// Matches CourseUtils.cleanSemester and the server's sync.norm_semester().
String normSemester(String? s) {
  final c = (s ?? '').trim().toLowerCase().replaceAll(RegExp(r'[-_\s]'), '');
  final yearFirst = RegExp(r'^(\d{4})([a-z]+)$').firstMatch(c);
  return yearFirst == null ? c : '${yearFirst.group(2)}${yearFirst.group(1)}';
}

/// Canonical course code: uppercase, no spaces/dashes/underscores
/// ("cse 101", "CSE-101" -> "CSE101"). Matches the server's sync.norm_course().
String normCourse(String? code) => (code ?? '').trim().toUpperCase().replaceAll(RegExp(r'[-_\s]'), '');

/// The semester before [s] ("spring2027" -> "fall2026"), or null if unparseable.
/// Bi-semester tracks have no summer.
String? previousSemester(String? s, {bool biSemester = false}) {
  final order = semesterOrder(s);
  if (order == null) return null;
  final year = order ~/ 10;
  return switch (order % 10) {
    1 => 'fall${year - 1}',
    2 => 'spring$year',
    _ => biSemester ? 'spring$year' : 'summer$year',
  };
}

/// Monotonic chronological key for a semester ("spring2026" -> 20261,
/// "summer2026" -> 20262, "fall2026" -> 20263), or null if unparseable.
int? semesterOrder(String? s) {
  final m = RegExp(r'^(spring|summer|fall)(\d{4})$').firstMatch(normSemester(s));
  if (m == null) return null;
  final term = switch (m.group(1)) {
    'spring' => 1,
    'summer' => 2,
    'fall' => 3,
    _ => 0,
  };
  return int.parse(m.group(2)!) * 10 + term;
}

/// True when [semester] is strictly before [activeSemester] (excludes the
/// current semester and any future/pre-advised semester such as [nextSemester]).
bool isPastSemester(String? semester, String? activeSemester, {String? nextSemester}) {
  final sem = normSemester(semester);
  final active = normSemester(activeSemester);
  if (sem.isEmpty || active.isEmpty || sem == active) return false;
  if (nextSemester != null && sem == normSemester(nextSemester)) return false;
  final semOrd = semesterOrder(sem);
  final activeOrd = semesterOrder(active);
  if (semOrd != null && activeOrd != null) return semOrd < activeOrd;
  return true;
}

class ScopeCatalog {
  ScopeCatalog._();

  static const userTables = <ScopeTable>[
    ScopeTable('profiles'),
    ScopeTable('enrollments'),
    ScopeTable('completed_courses'),
    ScopeTable('semester_course_marks'),
    ScopeTable('semester_summaries'),
    ScopeTable('semester_analytics'),
    ScopeTable('user_semester_states', pk: ['user_id', 'semester_code']),
    ScopeTable('schedule_exceptions'),
    ScopeTable('tasks'),
    ScopeTable('user_drafts'),
    // The user's own reviews (any status). Approved reviews of everyone live under 'faculty_reviews'.
    ScopeTable('faculty_reviews', local: 'my_faculty_reviews'),
  ];

  static const notifTables = <ScopeTable>[ScopeTable('notifications')];

  static const metaTables = <ScopeTable>[
    ScopeTable('active_semester', pk: ['track'], style: PullStyle.full),
    ScopeTable('semesters', pk: ['code'], style: PullStyle.full),
  ];

  static const referenceTables = <ScopeTable>[
    ScopeTable('programs', pk: ['program_code'], style: PullStyle.full),
    ScopeTable('grade_scale', pk: ['grade', 'policy'], style: PullStyle.full),
    ScopeTable('scholarship_policies', style: PullStyle.full),
    ScopeTable('tutorials', style: PullStyle.full),
    ScopeTable('app_config', pk: ['key'], style: PullStyle.full),
    ScopeTable('course_metadata', pk: ['code']),
  ];

  /// Admin screen locks. Own scope, so a device that has never pulled it does so
  /// on its next sync, and a server without it fails only this scope.
  static const lockTables = <ScopeTable>[
    ScopeTable('screen_locks', pk: ['path'], style: PullStyle.full),
  ];

  static const facultyTables = <ScopeTable>[
    ScopeTable('faculty_master'),
    ScopeTable('faculty_office_hours'),
  ];

  static const reviewTables = <ScopeTable>[ScopeTable('faculty_reviews')];

  static String userScope(String uid) => 'user:$uid';
  static String notifsScope(String uid) => 'notifs:$uid';
  static String coursesScope(String sem) => 'courses:${normSemester(sem)}';
  static String calendarScope(String sem) => 'calendar:${normSemester(sem)}';

  /// Tables of a scope. [semesterTables] = server's list of existing per-semester tables
  /// (from sync_check), so a missing `calendar_<sem>_phrm_llb` is never requested.
  static List<ScopeTable> tablesFor(String scope, {Set<String> semesterTables = const {}}) {
    final kind = scope.split(':').first;
    final arg = scope.contains(':') ? scope.substring(scope.indexOf(':') + 1) : '';
    switch (kind) {
      case 'user':
        return userTables;
      case 'notifs':
        return notifTables;
      case 'meta':
        return metaTables;
      case 'reference':
        return referenceTables;
      case 'locks':
        return lockTables;
      case 'faculty':
        return facultyTables;
      case 'reviews':
        return reviewTables;
      case 'courses':
        final t = 'courses_$arg';
        return semesterTables.contains(t) ? [ScopeTable(t)] : const [];
      case 'calendar':
        return [
          for (final t in ['calendar_$arg', 'calendar_${arg}_phrm_llb', 'calendar_${arg}_grad', 'calendar_${arg}_mphrm_llm'])
            if (semesterTables.contains(t)) ScopeTable(t, style: PullStyle.full),
        ];
    }
    return const [];
  }

  /// Semester key of a row, for the indexed `synced_rows.semester` column.
  static String? semesterOf(String localTable, Map<String, dynamic> row) {
    final m = RegExp(r'^(?:courses|calendar)_([a-z]+\d{4})(?:_phrm_llb|_grad|_mphrm_llm)?$').firstMatch(localTable);
    if (m != null) return m.group(1);
    final s = row['semester_code'] ?? row['semester'];
    if (s is String && s.isNotEmpty) return normSemester(s);
    return null;
  }

  /// Scope that keeps local table [localTable] (`my_faculty_reviews` for the user's own
  /// reviews), or null when the table is not synced. User tables need [userId].
  static String? scopeOf(String localTable, {String? userId}) {
    bool kept(List<ScopeTable> tables) => tables.any((t) => t.local == localTable);
    if (kept(userTables)) return userId == null ? null : userScope(userId);
    if (kept(notifTables)) return userId == null ? null : notifsScope(userId);
    if (kept(metaTables)) return 'meta';
    if (kept(referenceTables)) return 'reference';
    if (kept(lockTables)) return 'locks';
    if (kept(facultyTables)) return 'faculty';
    if (kept(reviewTables)) return 'reviews';
    final m = RegExp(r'^(courses|calendar)_([a-z]+\d{4})(?:_phrm_llb|_grad|_mphrm_llm)?$').firstMatch(localTable);
    if (m == null) return null;
    return m.group(1) == 'courses' ? coursesScope(m.group(2)!) : calendarScope(m.group(2)!);
  }

  /// Local table name for a server table within a scope (only differs for own reviews).
  static String localTableFor(String scope, String serverTable) {
    for (final t in tablesFor(scope, semesterTables: {serverTable})) {
      if (t.server == serverTable) return t.local;
    }
    return serverTable;
  }
}
