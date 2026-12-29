const Map<String, List<String>> _kCompoundDays = {
  'ST': ['S', 'T'],
  'SR': ['S', 'R'],
  'MW': ['M', 'W'],
  'TR': ['T', 'R'],
  'RA': ['R', 'A'],
  'MR': ['M', 'R'],
  'SW': ['S', 'W'],
};

const _dayNames = {'S': 'Sun', 'M': 'Mon', 'T': 'Tue', 'W': 'Wed', 'R': 'Thu', 'F': 'Fri', 'A': 'Sat'};

/// "Mon, Wed 10:10 to 11:40 AM" for the portal's "MW 10:10 AM-11:40 AM". What
/// it cannot read stays as the portal wrote it.
String friendlyTiming(String timing) {
  final raw = timing.trim();
  if (raw.isEmpty || raw.toUpperCase() == 'TBA') return 'Time not announced';
  final byTime = <String, List<String>>{};
  for (final slot in raw.split(RegExp(r'[,;]\s*'))) {
    final m = RegExp(r'^([A-Z]+)\s+0?(\d{1,2}:\d{2})\s*(AM|PM)?\s*-\s*0?(\d{1,2}:\d{2})\s*(AM|PM)', caseSensitive: false)
        .firstMatch(slot.trim());
    final days = m?.group(1)!.toUpperCase().split('').map((d) => _dayNames[d]);
    if (m == null || days!.contains(null)) return raw;
    // "S 1:30PM-3:00PM, R 1:30PM-3:00PM" is one line: "Sun, Thu 1:30 to 3:00 PM".
    byTime.putIfAbsent('${m.group(2)} to ${m.group(4)} ${m.group(5)!.toUpperCase()}', () => []).addAll(days.cast());
  }
  const week = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
  return [
    for (final e in byTime.entries)
      '${(e.value.toSet().toList()..sort((a, b) => week.indexOf(a).compareTo(week.indexOf(b)))).join(', ')} ${e.key}',
  ].join('\n');
}

int? _parseTimeMin(String raw) {
  final m = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)', caseSensitive: false).firstMatch(raw);
  if (m == null) return null;
  var h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  final p = m.group(3)!.toUpperCase();
  if (p == 'PM' && h != 12) h += 12;
  if (p == 'AM' && h == 12) h = 0;
  return h * 60 + min;
}

List<Map<String, dynamic>> _parseTimingSlots(String timing) {
  if (timing.isEmpty || timing.toUpperCase() == 'TBA') return [];
  final out = <Map<String, dynamic>>[];
  for (final slot in timing.split(RegExp(r'[,;]\s*'))) {
    final trimmed = slot.trim();
    if (trimmed.isEmpty) continue;
    final spaceIdx = trimmed.indexOf(' ');
    if (spaceIdx <= 0) continue;
    final dayCode = trimmed.substring(0, spaceIdx).trim().toUpperCase();
    final timePart = trimmed.substring(spaceIdx + 1).trim();
    final tm = RegExp(
      r'(\d{1,2}:\d{2}\s*(?:AM|PM)?)\s*-\s*(\d{1,2}:\d{2}\s*(?:AM|PM))',
      caseSensitive: false,
    ).firstMatch(timePart);
    if (tm == null) continue;
    var sRaw = tm.group(1)!.trim();
    final eRaw = tm.group(2)!.trim();
    if (!RegExp(r'(AM|PM)', caseSensitive: false).hasMatch(sRaw)) {
      final ep = RegExp(r'(AM|PM)', caseSensitive: false).firstMatch(eRaw);
      if (ep != null) sRaw = '$sRaw ${ep.group(1)}';
    }
    final sMin = _parseTimeMin(sRaw);
    final eMin = _parseTimeMin(eRaw);
    if (sMin == null || eMin == null) continue;
    final days = _kCompoundDays[dayCode] ?? dayCode.split('');
    for (final d in days) {
      out.add({'day': d, 'start': sMin, 'end': eMin});
    }
  }
  return out;
}

bool hasScheduleClash(List<Map<String, dynamic>> items) {
  final allSlots = <Map<String, dynamic>>[];
  for (final item in items) {
    final slots = _parseTimingSlots((item['timing'] ?? '').toString());
    for (final s in slots) {
      for (final prev in allSlots) {
        if (s['day'] == prev['day'] &&
            (s['start'] as int) < (prev['end'] as int) &&
            (prev['start'] as int) < (s['end'] as int)) {
          return true;
        }
      }
    }
    allSlots.addAll(slots);
  }
  return false;
}

/// Returns primary (non-paired-lab) course codes in the user's priority order.
List<String> primaryCourseOrder(Map<String, List<Map<String, dynamic>>> coursePreferences) {
  final primaryKeys = <String>[];
  for (final k in coursePreferences.keys) {
    if (k.endsWith(' LAB') && coursePreferences.containsKey(k.replaceAll(' LAB', '').trim())) {
      continue;
    }
    primaryKeys.add(k);
  }
  return primaryKeys;
}

/// Generates clash-free combinations ranked by preference order across all selected courses,
/// preserving the user's course priority order.
List<Map<String, dynamic>> buildRankedCombinations(
  Map<String, List<Map<String, dynamic>>> coursePreferences, {
  int maxCombos = 40,
}) {
  if (coursePreferences.isEmpty) return [];

  final primaryKeys = primaryCourseOrder(coursePreferences);

  final valid = <({int score, List<Map<String, dynamic>> courses, bool hasClash})>[];
  final fallback = <({int score, List<Map<String, dynamic>> courses, bool hasClash})>[];

  void backtrack(int idx, int score, List<Map<String, dynamic>> current) {
    if (valid.length >= maxCombos * 3) return;
    if (idx == primaryKeys.length) {
      final clash = hasScheduleClash(current);
      final entry = (score: score, courses: List<Map<String, dynamic>>.from(current), hasClash: clash);
      if (!clash) {
        valid.add(entry);
      } else if (fallback.length < 10) {
        fallback.add(entry);
      }
      return;
    }

    final code = primaryKeys[idx];
    // The server registers by this code, so it never depends on the saved pick.
    List<Map<String, dynamic>>? coded(String key) =>
        coursePreferences[key]?.map((p) => {...p, 'course_code': key}).toList();
    final prefs = coded(code) ?? [];
    final labPrefs = coded('$code LAB');

    for (int pIdx = 0; pIdx < prefs.length; pIdx++) {
      final sec = prefs[pIdx];
      final added = <Map<String, dynamic>>[sec];
      if (labPrefs != null && labPrefs.isNotEmpty) {
        added.add(labPrefs.firstWhere(
          (lp) => lp['section'].toString() == sec['section'].toString(),
          orElse: () => labPrefs.first,
        ));
      }
      current.addAll(added);
      if (!hasScheduleClash(current) || valid.isEmpty) {
        backtrack(idx + 1, score + pIdx, current);
      }
      current.removeRange(current.length - added.length, current.length);
    }
  }

  backtrack(0, 0, []);

  final source = valid.isNotEmpty ? valid : fallback;
  source.sort((a, b) => a.score.compareTo(b.score));
  final capped = source.take(maxCombos).toList();

  return List.generate(capped.length, (i) {
    final item = capped[i];
    return {
      'tier': i + 1,
      'name': 'Combination #${i + 1}',
      'has_clash': item.hasClash,
      'courses': item.courses
          .map((c) => {
                'course_code': c['course_code'],
                'section': c['section'],
                'section_id': c['section_id'] ?? 0,
                'faculty': c['faculty'] ?? 'TBA',
                'timing': c['timing'] ?? 'TBA',
              })
          .toList(),
    };
  });
}
