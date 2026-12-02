import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_badge.dart';

const Map<String, List<String>> _kCompoundDays = {
  'ST': ['S', 'T'],
  'SR': ['S', 'R'],
  'MW': ['M', 'W'],
  'TR': ['T', 'R'],
  'RA': ['R', 'A'],
  'MR': ['M', 'R'],
  'SW': ['S', 'W'],
};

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
    final prefs = coursePreferences[code] ?? [];
    final labPrefs = coursePreferences['$code LAB'];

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

void showCombinationsPreviewSheet(
  BuildContext context,
  List<Map<String, dynamic>> combos,
) {
  final colors = context.ewuColors;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (_, scrollController) => Padding(
        padding: const EdgeInsets.all(EwuSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_mosaic_rounded, color: colors.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Generated Combinations (${combos.length})',
                    style: GoogleFonts.sora(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            Text(
              'Ranked by your faculty priority order. Clash-free routines are prioritized first.',
              style: EwuText.caption(colors.textSecondary),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: combos.isEmpty
                  ? Center(
                      child: Text(
                        'Select at least 1 course & faculty section first.',
                        style: EwuText.body(colors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: combos.length,
                      itemBuilder: (_, idx) {
                        final combo = combos[idx];
                        final hasClash = combo['has_clash'] == true;
                        final courses = List<Map<String, dynamic>>.from(combo['courses'] as List);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.surfaceRaised.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(EwuRadius.card),
                            border: Border.all(
                              color: hasClash
                                  ? colors.error.withValues(alpha: 0.6)
                                  : idx == 0
                                      ? colors.accent
                                      : colors.borderSubtle,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Tier ${combo['tier']}${idx == 0 ? ' (Dream Routine)' : ''}',
                                    style: GoogleFonts.sora(
                                      color: idx == 0 ? colors.accent : colors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const Spacer(),
                                  EwuBadge(
                                    label: hasClash ? 'Time Clash' : 'Clash-Free',
                                    color: hasClash ? colors.error : colors.success,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...courses.map(
                                (c) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 82,
                                        child: Text(
                                          c['course_code'].toString(),
                                          style: EwuText.label(colors.textPrimary, weight: FontWeight.bold),
                                        ),
                                      ),
                                      Text(
                                        'Sec ${c['section']} (${c['faculty']})',
                                        style: EwuText.caption(colors.accent),
                                      ),
                                      const Spacer(),
                                      Flexible(
                                        child: Text(
                                          c['timing'].toString(),
                                          style: EwuText.caption(colors.textMuted),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}
