import 'package:flutter/material.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../../../core/widgets/primitives/ewu_search_field.dart';
import '../../../../../core/widgets/primitives/ewu_stats.dart';
import '../section_tile.dart';
import 'sniper_combinations.dart';

String courseCodeOf(Map<String, dynamic> course) => '${course['course_code'] ?? ''}'.trim().toUpperCase();

String courseTitleOf(Map<String, dynamic> course) {
  final t = '${course['title'] ?? course['course_title'] ?? course['course_name'] ?? ''}'.trim();
  return t.isEmpty ? courseCodeOf(course) : t;
}

List<Map<String, dynamic>> courseSectionsOf(Map<String, dynamic> course) {
  final raw = course['sections'] is List
      ? course['sections'] as List
      : course['sections_map'] is Map
          ? (course['sections_map'] as Map).values
          : const [];
  return [for (final e in raw) Map<String, dynamic>.from(e as Map)]
    ..sort((a, b) => (int.tryParse('${a['section']}') ?? 999).compareTo(int.tryParse('${b['section']}') ?? 999));
}

/// Picks sections for next semester: the student's courses first, then every
/// other open course.
class SniperFacultyTab extends StatefulWidget {
  final List<Map<String, dynamic>> catalog;
  final Map<String, List<Map<String, dynamic>>> picks;
  final double creditsDone;

  /// "Saved", or null.
  final String? savedLabel;
  final void Function(String code, Map<String, dynamic> section) onToggle;
  final ValueChanged<List<String>> onReorder;
  final VoidCallback onSeeChoices;

  const SniperFacultyTab({
    super.key,
    required this.catalog,
    required this.picks,
    required this.creditsDone,
    required this.savedLabel,
    required this.onToggle,
    required this.onReorder,
    required this.onSeeChoices,
  });

  @override
  State<SniperFacultyTab> createState() => _SniperFacultyTabState();
}

class _SniperFacultyTabState extends State<SniperFacultyTab> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  final _open = <String>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.ewuColors;
    final byCode = {for (final course in widget.catalog) courseCodeOf(course): course};
    // A lab always follows its theory section, so it is shown with it.
    final codes = [
      for (final code in byCode.keys)
        if (!(code.endsWith(' LAB') && byCode.containsKey(code.replaceAll(' LAB', '').trim()))) code,
    ];
    final q = _search.text.trim().toUpperCase();
    bool matches(String code) {
      final course = byCode[code];
      if (q.isEmpty || code.contains(q)) return true;
      return course != null &&
          (courseTitleOf(course).toUpperCase().contains(q) ||
              courseSectionsOf(course).any((s) => '${s['faculty'] ?? s['faculty_name'] ?? ''}'.toUpperCase().contains(q)));
    }

    final order = primaryCourseOrder(widget.picks);
    final mine = order.where(matches).toList();
    final others = codes.where((code) => !order.contains(code) && matches(code)).toList();

    Widget card(String code) => _CourseCard(
          key: ValueKey(code),
          code: code,
          course: byCode[code],
          lab: byCode['$code LAB'],
          picks: widget.picks[code] ?? const [],
          open: _open.contains(code),
          onOpen: () => setState(() => _open.contains(code) ? _open.remove(code) : _open.add(code)),
          onToggle: (s) => widget.onToggle(code, s),
        );

    final credits = widget.creditsDone;
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, 0),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${credits == credits.roundToDouble() ? credits.round() : credits} credits done, ${codes.length} courses open',
                            style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                          ),
                        ),
                        if (widget.savedLabel != null)
                          Text(widget.savedLabel!, style: EwuText.label(c.success, weight: FontWeight.w500)),
                      ],
                    ),
                    const SizedBox(height: EwuSpace.sm),
                    EwuSearchField(controller: _search, hint: 'Course or teacher', onChanged: (_) => setState(() {})),
                    if (mine.isNotEmpty)
                      Row(
                        children: [
                          Expanded(child: EwuHeading('Your ${order.length} ${order.length == 1 ? 'course' : 'courses'}')),
                          if (order.length > 1)
                            TextButton(onPressed: () => _changeOrder(order), child: const Text('Change order')),
                        ],
                      ),
                    for (final code in mine) card(code),
                    if (others.isNotEmpty) EwuHeading(order.isEmpty ? 'Open courses' : 'Other courses'),
                    if (mine.isEmpty && others.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: EwuEmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No courses found',
                          subtitle: widget.catalog.isEmpty ? 'Tap the refresh button above.' : 'Try fewer letters.',
                        ),
                      ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.md),
                sliver: SliverList.builder(itemCount: others.length, itemBuilder: (_, i) => card(others[i])),
              ),
            ],
          ),
        ),
        if (order.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
            child: SizedBox(
              width: double.infinity,
              child: EwuPillButton(label: 'See combinations', height: 52, onPressed: widget.onSeeChoices),
            ),
          ),
      ],
    );
  }

  Future<void> _changeOrder(List<String> order) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: context.ewuColors.bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => _OrderSheet(order: order, picks: widget.picks, onChanged: widget.onReorder),
      );
}

class _CourseCard extends StatelessWidget {
  final String code;
  final Map<String, dynamic>? course;
  final Map<String, dynamic>? lab;
  final List<Map<String, dynamic>> picks;
  final bool open;
  final VoidCallback onOpen;
  final ValueChanged<Map<String, dynamic>> onToggle;
  const _CourseCard({
    super.key,
    required this.code,
    required this.course,
    required this.lab,
    required this.picks,
    required this.open,
    required this.onOpen,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    // A course that left the catalog still shows the sections picked earlier.
    final sections = course == null ? picks : courseSectionsOf(course!);
    final labs = lab == null ? const <Map<String, dynamic>>[] : courseSectionsOf(lab!);
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.sm),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    EwuCourseCode(code),
                    const SizedBox(width: EwuSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(course == null ? code : courseTitleOf(course!),
                              style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                          Text(
                            open
                                ? 'Tap sections in the order you want them'
                                : picks.isEmpty
                                    ? '${sections.length} ${sections.length == 1 ? 'section' : 'sections'}'
                                    : '${picks.length} ${picks.length == 1 ? 'section' : 'sections'} picked',
                            style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                          ),
                        ],
                      ),
                    ),
                    Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: c.textSecondary, semanticLabel: open ? 'Close' : 'Open'),
                  ],
                ),
              ),
            ),
            if (open) ...[
              Divider(height: 1, indent: 16, endIndent: 16, color: c.borderSubtle),
              for (final s in sections)
                () {
                  final number = '${s['section'] ?? '1'}'.trim();
                  final at = picks.indexWhere((p) => '${p['section']}'.trim() == number);
                  final labTime = labs.where((l) => '${l['section']}'.trim() == number).firstOrNull?['timing'];
                  final left = (s['available'] as num?)?.toInt();
                  final total = int.tryParse('${s['capacity'] ?? ''}'.split('/').last.trim());
                  return SectionTile(
                    section: number,
                    faculty: '${s['faculty'] ?? s['faculty_name'] ?? 'TBA'}',
                    times: [
                      friendlyTiming('${s['timing'] ?? ''}'),
                      if (labTime != null) 'Lab: ${friendlyTiming('$labTime')}',
                    ],
                    seats: SectionSeats(left: left, total: total),
                    leading: _Number(at == -1 ? null : at + 1),
                    selected: at != -1,
                    onTap: () => onToggle(s),
                  );
                }(),
              const SizedBox(height: EwuSpace.xs),
            ],
          ],
        ),
      ),
    );
  }
}

/// The place of a section in the student's order, or an empty circle.
class _Number extends StatelessWidget {
  final int? value;
  const _Number(this.value);

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: value == null ? c.surfaceRaised : c.accent),
      child: value == null
          ? null
          : Text('$value', textScaler: TextScaler.noScaling, style: EwuText.label(c.onAccent)),
    );
  }
}

class _OrderSheet extends StatefulWidget {
  final List<String> order;
  final Map<String, List<Map<String, dynamic>>> picks;
  final ValueChanged<List<String>> onChanged;
  const _OrderSheet({required this.order, required this.picks, required this.onChanged});

  @override
  State<_OrderSheet> createState() => _OrderSheetState();
}

class _OrderSheetState extends State<_OrderSheet> {
  late final _order = [...widget.order];

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.lg, EwuSpace.lg, EwuSpace.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Which course first?', style: EwuText.title(c.textPrimary)),
          const SizedBox(height: EwuSpace.xxs),
          Text('We register from the top. Drag to change it.', style: EwuText.body(c.textSecondary)),
          const SizedBox(height: EwuSpace.sm),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              itemCount: _order.length,
              onReorderItem: (from, to) {
                setState(() => _order.insert(to, _order.removeAt(from)));
                widget.onChanged([..._order]);
              },
              itemBuilder: (_, i) {
                final first = widget.picks[_order[i]]?.firstOrNull;
                return EwuGroup(
                  key: ValueKey(_order[i]),
                  margin: const EdgeInsets.only(bottom: EwuSpace.xs),
                  children: [
                    EwuRow(
                      title: '${i + 1}. ${_order[i]}',
                      subtitle: first == null ? null : 'First choice: section ${first['section']}, ${first['faculty']}',
                      trailing: Icon(Icons.drag_handle_rounded, color: c.textMuted),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: EwuSpace.xs),
          EwuPillButton(label: 'Done', height: 52, onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}
