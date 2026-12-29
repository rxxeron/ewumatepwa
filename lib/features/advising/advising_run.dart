import '../../core/web/session_passwords.dart';

/// The time in Bangladesh, whatever this phone's clock is set to. Advising
/// times are kept the same way: as the university writes them.
DateTime bdtNow() {
  final t = DateTime.now().toUtc().add(const Duration(hours: 6));
  return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
}

/// "2d 23h 30m", and with seconds in the last hour: "5m 12s".
String countdownText(Duration left) {
  if (left.inDays > 0) return '${left.inDays}d ${left.inHours % 24}h ${left.inMinutes % 60}m';
  if (left.inHours > 0) return '${left.inHours}h ${left.inMinutes % 60}m';
  return '${left.inMinutes}m ${left.inSeconds % 60}s';
}

/// States in which the server is waiting for the start time.
const armedStates = {'ARMED', 'DORMANT_STEALTH'};

/// States a run never leaves.
const finishedStates = {'COMPLETED', 'FAILED', 'CANCELLED', 'DISARMED'};

enum RunStep { done, trying, next, failed }

/// How one course of the plan is doing.
class RunCourse {
  final String code;
  final RunStep step;
  final String text;
  const RunCourse(this.code, this.step, this.text);

  /// Reads the server's answers for the courses in [plan] (code to the sections
  /// wanted, best first).
  static List<RunCourse> read({
    required Map<String, List<Map<String, dynamic>>> plan,
    required Map<String, dynamic> enrolled,
    required Map<String, dynamic> results,
    required String state,
  }) {
    final over = finishedStates.contains(state);
    return [
      for (final MapEntry(key: code, value: wanted) in plan.entries)
        () {
          final got = enrolled[code];
          if (got != null) {
            final section = '${got is Map ? got['section'] : got}';
            final first = '${wanted.firstOrNull?['section'] ?? ''}';
            return RunCourse(code, RunStep.done,
                first.isEmpty || first == section ? 'Got section $section' : 'Section $first was not free, got section $section');
          }
          final r = results[code];
          if (r is Map) {
            final said = '${r['message'] ?? ''}'.trim(), section = '${r['section'] ?? ''}';
            final text = [if (section.isNotEmpty) 'Section $section', if (said.isNotEmpty) said].join(': ');
            return RunCourse(code, over || r['permanent'] == true ? RunStep.failed : RunStep.trying,
                text.isEmpty ? (over ? 'Not added' : 'Trying') : text);
          }
          return over ? RunCourse(code, RunStep.failed, 'Not added') : RunCourse(code, RunStep.next, 'Up next');
        }(),
    ];
  }
}

/// The server's log as a student can read it: the time and what happened.
/// Lines about the server's own work are left out.
List<({String time, String text})> readableLog(List<String> lines) {
  const plain = {
    'MISSION ACCOMPLISHED': 'All courses added',
    'FAILED: Incorrect': 'Wrong student ID or password',
    'STOPPED: Advising Sniper': 'Turned off by the admin',
    'STOPPED: All remaining': 'The portal refused the remaining courses',
    'TIMEOUT': 'Stopped: it took too long',
    'TARGET WINDOW UNLOCKED': 'Advising opened',
    'T-20s': 'Signing in',
    'Manual advising started': 'Started',
    'Sniper armed': 'Plan saved for your start time',
  };
  final out = <({String time, String text})>[];
  for (final line in lines) {
    final m = RegExp(r'^\[(\d{2}):(\d{2}:\d{2})([.\d]*)\]\s*(.+)$').firstMatch(line);
    if (m == null) continue;
    // The first line of a run is written in UTC, the ones with fractions in local time.
    final hour = (int.parse(m.group(1)!) + (m.group(3)!.isEmpty ? 6 : 0)) % 24;
    final time = '${hour.toString().padLeft(2, '0')}:${m.group(2)}';
    final said = m.group(4)!;
    String? text = plain.entries.where((e) => said.startsWith(e.key)).firstOrNull?.value;
    if (text == null) {
      final course = RegExp(r'^(SUCCESS|FAILOVER|SKIPPED|RETRYABLE ERROR)[^:]*:\s*(.+?) Sec (\S+)(?: \(Tier \d+\))? -> (.*)$').firstMatch(said);
      if (course != null) {
        final where = '${course.group(2)} section ${course.group(3)}';
        text = course.group(1) == 'SUCCESS' ? '$where added' : '$where: ${course.group(4)}';
      } else if (said.startsWith('Already advised')) {
        text = said
            .replaceFirst('Already advised on portal: ', 'Already on your portal: ')
            .replaceFirst(' Skipping these courses.', '')
            .replaceAll(' Sec ', ' section ');
      } else if (said.startsWith('PORTAL')) {
        text = said.replaceFirst(RegExp(r'^PORTAL[^:]*:\s*'), '');
      }
    }
    if (text != null && (out.isEmpty || out.last.text != text)) out.add((time: time, text: text));
  }
  return out;
}

/// The portal password typed on the advising page, for the signed-in student
/// only. Kept in memory, never in the browser.
class AdvisingPasswordStore {
  static String _key(String userId) => 'advising_portal_password_$userId';

  static Future<String?> read(String userId) async => SessionPasswords.read(_key(userId));
  static Future<void> write(String userId, String password) async => SessionPasswords.write(_key(userId), password);
}
