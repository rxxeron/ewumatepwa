import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_badge.dart';
import 'sniper_combinations.dart';

class SniperFacultyTab extends StatelessWidget {
  const SniperFacultyTab({
    super.key,
    required this.catalogCourses,
    required this.coursePreferences,
    required this.searchQuery,
    required this.showSelectedOnly,
    required this.combosCount,
    required this.isSavingToCloud,
    required this.onSearchChanged,
    required this.onSelectedOnlyChanged,
    required this.onToggleSection,
    required this.onReorderCourses,
    required this.onViewCombos,
    required this.onSaveAndAutomate,
  });

  final List<Map<String, dynamic>> catalogCourses;
  final Map<String, List<Map<String, dynamic>>> coursePreferences;
  final String searchQuery;
  final bool showSelectedOnly;
  final int combosCount;
  final bool isSavingToCloud;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<bool> onSelectedOnlyChanged;
  final void Function(String courseCode, Map<String, dynamic> section) onToggleSection;
  final ValueChanged<List<String>> onReorderCourses;
  final VoidCallback onViewCombos;
  final VoidCallback onSaveAndAutomate;

  List<Map<String, dynamic>> _extractSections(Map<String, dynamic> course) {
    if (course['sections'] is List) {
      return (course['sections'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    if (course['sections_map'] is Map) {
      return (course['sections_map'] as Map).values.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final q = searchQuery.trim().toUpperCase();

    final filtered = catalogCourses.where((c) {
      final code = (c['course_code'] ?? '').toString().toUpperCase();
      final title = (c['title'] ?? c['course_title'] ?? '').toString().toUpperCase();
      if (showSelectedOnly && !coursePreferences.containsKey(code)) return false;
      if (q.isEmpty) return true;
      if (code.contains(q) || title.contains(q)) return true;
      return _extractSections(c).any((s) => (s['faculty'] ?? '').toString().toUpperCase().contains(q));
    }).toList();

    final primaryOrder = primaryCourseOrder(coursePreferences);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(EwuSpace.md, 6, EwuSpace.md, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: onSearchChanged,
                  style: TextStyle(color: colors.textPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search course or faculty (e.g. CSE103, NYA)...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                    prefixIcon: Icon(Icons.search_rounded, color: colors.accent, size: 20),
                    filled: true,
                    fillColor: colors.surface.withValues(alpha: 0.7),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(EwuRadius.chip),
                      borderSide: BorderSide(color: colors.borderSubtle),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text('Selected (${coursePreferences.length})'),
                selected: showSelectedOnly,
                selectedColor: colors.accent.withValues(alpha: 0.25),
                labelStyle: EwuText.caption(showSelectedOnly ? colors.accent : colors.textSecondary),
                onSelected: onSelectedOnlyChanged,
              ),
            ],
          ),
        ),
        if (primaryOrder.length > 1)
          _buildPriorityBar(context, colors, primaryOrder),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    catalogCourses.isEmpty
                        ? 'No courses loaded. Tap the sync icon at top right.'
                        : 'No courses match "$searchQuery"',
                    style: EwuText.body(colors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(EwuSpace.md, 4, EwuSpace.md, 16),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) => _buildCourseCard(context, colors, filtered[idx], primaryOrder),
                ),
        ),
        if (coursePreferences.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(EwuSpace.md, 10, EwuSpace.md, 14),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.95),
              border: Border(top: BorderSide(color: colors.borderSubtle)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.auto_awesome_mosaic_rounded, size: 18),
                    label: Text('Combos ($combosCount)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.accent,
                      side: BorderSide(color: colors.accent),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
                    ),
                    onPressed: onViewCombos,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: isSavingToCloud
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                          )
                        : const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: const Text('Save Choices'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.surface,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
                    ),
                    onPressed: isSavingToCloud ? null : onSaveAndAutomate,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPriorityBar(BuildContext context, EwuColors colors, List<String> primaryOrder) {
    return Container(
      margin: const EdgeInsets.fromLTRB(EwuSpace.md, 0, EwuSpace.md, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceRaised.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(EwuRadius.chip),
        border: Border.all(color: colors.borderSubtle.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.low_priority_rounded, size: 16, color: colors.accent),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(primaryOrder.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: (i == 0 ? colors.accent : colors.surface).withValues(alpha: i == 0 ? 0.2 : 0.85),
                        borderRadius: BorderRadius.circular(EwuRadius.pill),
                        border: Border.all(color: i == 0 ? colors.accent : colors.borderSubtle),
                      ),
                      child: Text(
                        '${i + 1}. ${primaryOrder[i]}',
                        style: EwuText.caption(i == 0 ? colors.accent : colors.textSecondary),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: () => _showPriorityReorderSheet(context, primaryOrder),
            borderRadius: BorderRadius.circular(EwuRadius.pill),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                'Reorder',
                style: EwuText.caption(colors.accent).copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPriorityReorderSheet(BuildContext context, List<String> initialOrder) {
    final working = List<String>.from(initialOrder);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final colors = ctx.ewuColors;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
                    child: Row(
                      children: [
                        Icon(Icons.drag_indicator_rounded, color: colors.accent, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Course Firing Priority',
                                style: GoogleFonts.sora(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'Top course fires first & probes the portal gate',
                                style: EwuText.caption(colors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            onReorderCourses(working);
                            Navigator.pop(ctx);
                          },
                          child: Text('Done', style: TextStyle(color: colors.accent, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: ReorderableListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      itemCount: working.length,
                      onReorderItem: (oldIndex, newIndex) {
                        setSheetState(() {
                          final item = working.removeAt(oldIndex);
                          working.insert(newIndex, item);
                        });
                        onReorderCourses(working);
                      },
                      itemBuilder: (_, idx) {
                        final code = working[idx];
                        final firstSec = (coursePreferences[code] ?? const []).firstOrNull;
                        final subtitle = firstSec != null
                            ? '1st choice: Sec ${firstSec['section']} (${firstSec['faculty']})'
                            : '';
                        return Container(
                          key: ValueKey(code),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: colors.surfaceRaised,
                            borderRadius: BorderRadius.circular(EwuRadius.chip),
                            border: Border.all(
                              color: idx == 0 ? colors.accent.withValues(alpha: 0.7) : colors.borderSubtle,
                            ),
                          ),
                          child: ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 14,
                              backgroundColor: (idx == 0 ? colors.accent : colors.surface).withValues(alpha: 0.25),
                              child: Text(
                                '${idx + 1}',
                                style: EwuText.caption(idx == 0 ? colors.accent : colors.textPrimary)
                                    .copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(
                              code,
                              style: GoogleFonts.sora(
                                color: idx == 0 ? colors.accent : colors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: subtitle.isNotEmpty
                                ? Text(subtitle, style: EwuText.caption(colors.textSecondary))
                                : null,
                            trailing: Icon(Icons.drag_handle_rounded, color: colors.textMuted),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCourseCard(
    BuildContext context,
    EwuColors colors,
    Map<String, dynamic> course,
    List<String> primaryOrder,
  ) {
    final code = (course['course_code'] ?? '').toString().trim().toUpperCase();
    final priorityIdx = primaryOrder.indexOf(code);
    final credits = course['credits']?.toString() ?? '3.0';
    final sections = _extractSections(course);
    final prefs = coursePreferences[code] ?? [];
    final isLabSynced = prefs.any((p) => p['is_paired_auto'] == true);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(EwuRadius.card),
        border: Border.all(
          color: prefs.isNotEmpty
              ? colors.accent.withValues(alpha: 0.7)
              : colors.borderSubtle.withValues(alpha: 0.4),
          width: prefs.isNotEmpty ? 1.4 : 1.0,
        ),
      ),
      child: Material(
        color: colors.surfaceRaised.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          title: Row(
            children: [
              Text(
                code,
                style: GoogleFonts.sora(
                  color: prefs.isNotEmpty ? colors.accent : colors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(width: 8),
              EwuBadge(label: '$credits Cr', variant: EwuBadgeVariant.subtle),
              if (priorityIdx != -1) ...[
                const SizedBox(width: 6),
                EwuBadge(
                  label: 'P${priorityIdx + 1}',
                  color: priorityIdx == 0 ? colors.accent : colors.textSecondary,
                ),
              ],
              if (isLabSynced) ...[
                const SizedBox(width: 6),
                EwuBadge(label: 'Lab Synced', icon: Icons.link_rounded, color: colors.accentSecondary),
              ],
              const Spacer(),
              Text('${sections.length} Secs', style: EwuText.caption(colors.textSecondary)),
            ],
          ),
          subtitle: prefs.isEmpty
              ? Text(
                  'Tap to view faculties & pick as many preferences as you want',
                  style: EwuText.caption(colors.textMuted),
                )
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: List.generate(prefs.length, (i) {
                      final p = prefs[i];
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (i == 0 ? colors.accent : colors.surface).withValues(alpha: i == 0 ? 0.2 : 0.9),
                          borderRadius: BorderRadius.circular(EwuRadius.pill),
                          border: Border.all(color: i == 0 ? colors.accent : colors.borderSubtle),
                        ),
                        child: Text(
                          '#${i + 1} Sec ${p['section']} (${p['faculty']})',
                          style: EwuText.caption(i == 0 ? colors.accent : colors.textPrimary),
                        ),
                      );
                    }),
                  ),
                ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tap sections in priority order (pick as many as you want):',
                    style: EwuText.caption(colors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  ...sections.map((sec) => _buildSectionTile(colors, code, sec, prefs)),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildSectionTile(
    EwuColors colors,
    String code,
    Map<String, dynamic> sec,
    List<Map<String, dynamic>> prefs,
  ) {
    final secNum = sec['section']?.toString() ?? '1';
    final faculty = (sec['faculty'] ?? sec['faculty_name'] ?? 'TBA').toString();
    final timing = (sec['timing'] ?? 'TBA').toString();
    final room = (sec['room'] ?? '').toString();
    final available = (sec['available'] as num?)?.toInt() ?? 0;
    final capacity = (sec['capacity'] ?? '').toString();
    final prefIdx = prefs.indexWhere((p) => p['section'].toString() == secNum);
    final isSelected = prefIdx != -1;
    final seatColor = available == 0 ? colors.error : available <= 5 ? colors.warning : colors.success;

    return InkWell(
      onTap: () => onToggleSection(code, sec),
      borderRadius: BorderRadius.circular(EwuRadius.chip),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected ? colors.accent.withValues(alpha: 0.12) : colors.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(EwuRadius.chip),
          border: Border.all(
            color: isSelected ? colors.accent : colors.borderSubtle.withValues(alpha: 0.3),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (isSelected ? colors.accent : colors.accentSecondary).withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(color: isSelected ? colors.accent : colors.borderSubtle),
              ),
              child: Center(
                child: Text(
                  faculty.length >= 3 ? faculty.substring(0, 3).toUpperCase() : faculty,
                  style: GoogleFonts.sora(
                    color: isSelected ? colors.accent : colors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Sec $secNum • $faculty', style: EwuText.label(colors.textPrimary, weight: FontWeight.bold)),
                      if (room.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text('($room)', style: EwuText.caption(colors.textMuted)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(timing, style: EwuText.caption(colors.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: seatColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(EwuRadius.pill),
                  ),
                  child: Text(
                    '$available left${capacity.isNotEmpty ? " ($capacity)" : ""}',
                    style: EwuText.caption(seatColor),
                  ),
                ),
                const SizedBox(height: 4),
                if (isSelected)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.accent,
                      borderRadius: BorderRadius.circular(EwuRadius.pill),
                    ),
                    child: Text(
                      '#${prefIdx + 1} Choice',
                      style: GoogleFonts.sora(color: colors.surface, fontWeight: FontWeight.bold, fontSize: 10),
                    ),
                  )
                else
                  Text('+ Pick', style: EwuText.caption(colors.accent)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
