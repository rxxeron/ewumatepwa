import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/task.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/time_utils.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../dashboard/dashboard_logic.dart';
import 'schedule_day.dart';

/// The whole week as a timetable: days across, class times down. Tapping a day
/// or a class shows that day in full underneath.
class ScheduleWeekTab extends StatefulWidget {
  final List<Map<String, dynamic>> days;
  final List<Task> allTasks;
  final void Function(ScheduleItem item, String dateStr) onDeleteClass;
  final void Function(ScheduleItem item, String dateStr) onCancelClass;
  final DateTime Function() now;

  const ScheduleWeekTab({
    super.key,
    required this.days,
    required this.allTasks,
    required this.onDeleteClass,
    required this.onCancelClass,
    this.now = DateTime.now,
  });

  @override
  State<ScheduleWeekTab> createState() => _ScheduleWeekTabState();
}

class _ScheduleWeekTabState extends State<ScheduleWeekTab> {
  bool _nextWeek = false;
  String? _selected;

  static String _key(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  void _show({required bool next}) => setState(() {
        _nextWeek = next;
        _selected = null;
      });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final now = widget.now();
    // Sunday to Saturday, the week EWU runs on.
    final sunday = DateTime(now.year, now.month, now.day - now.weekday % 7 + (_nextWeek ? 7 : 0));
    final dates = [for (var i = 0; i < 7; i++) DateTime(sunday.year, sunday.month, sunday.day + i)];
    final byDate = {for (final d in widget.days) '${d['dateStr']}': d};
    final today = _key(now);
    final selected = _selected ?? (_nextWeek ? _key(dates.first) : today);

    List<ScheduleItem> classesOn(DateTime d) => byDate[_key(d)]?['classes'] as List<ScheduleItem>? ?? const [];
    final starts = {
      for (final d in dates)
        for (final c in classesOn(d)) TimeUtils.parseTime(c.startTime)
    }.toList()
      ..sort();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(EwuSpace.md, EwuSpace.sm, EwuSpace.md, 110),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${DateFormat('d MMM').format(dates.first)} to ${DateFormat('d MMM').format(dates.last)}',
                style: EwuText.headline(colors.textPrimary),
              ),
            ),
            IconButton(
              tooltip: 'This week',
              onPressed: _nextWeek ? () => _show(next: false) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: 'Next week',
              onPressed: _nextWeek ? null : () => _show(next: true),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: EwuSpace.xs),
        EwuSurfaceCard(
          padding: const EdgeInsets.fromLTRB(EwuSpace.xs, EwuSpace.sm, EwuSpace.xs, EwuSpace.sm),
          // The day and class backgrounds are painted on this, not under the card.
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                Row(
                  children: [
                    if (starts.isNotEmpty) const _TimeCell(null),
                    for (final d in dates)
                      Expanded(
                        child: _DayHead(
                          date: d,
                          isToday: _key(d) == today,
                          isSelected: _key(d) == selected,
                          isOff: byDate[_key(d)]?['isHoliday'] == true,
                          onTap: () => setState(() => _selected = _key(d)),
                        ),
                      ),
                  ],
                ),
                if (starts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: EwuSpace.md, bottom: EwuSpace.xxs),
                    child: Text(
                      _nextWeek ? 'No classes next week' : 'No classes this week',
                      style: EwuText.label(colors.textMuted, weight: FontWeight.w400),
                    ),
                  ),
                for (final start in starts)
                  Padding(
                    padding: const EdgeInsets.only(top: EwuSpace.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TimeCell(start),
                        for (final d in dates)
                          Expanded(
                            child: Column(
                              children: [
                                for (final c in classesOn(d))
                                  if (TimeUtils.parseTime(c.startTime) == start)
                                    _ClassCell(item: c, onTap: () => setState(() => _selected = _key(d))),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (byDate[selected] case final day?)
          ScheduleDay(
            day: day,
            allTasks: widget.allTasks,
            onDeleteClass: widget.onDeleteClass,
            onCancelClass: widget.onCancelClass,
          ),
      ],
    );
  }
}

class _TimeCell extends StatelessWidget {
  final int? minutes;
  const _TimeCell(this.minutes);

  @override
  Widget build(BuildContext context) {
    final m = minutes;
    if (m == null) return const SizedBox(width: 42);
    final hour = m ~/ 60 % 12 == 0 ? 12 : m ~/ 60 % 12;
    return SizedBox(
      width: 42,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '$hour:${(m % 60).toString().padLeft(2, '0')}',
            style: EwuText.caption(context.ewuColors.textMuted, tabular: true),
          ),
        ),
      ),
    );
  }
}

class _DayHead extends StatelessWidget {
  final DateTime date;
  final bool isToday;
  final bool isSelected;
  final bool isOff;
  final VoidCallback onTap;
  const _DayHead({
    required this.date,
    required this.isToday,
    required this.isSelected,
    required this.isOff,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final fg = isToday ? c.accent : (isOff ? c.textMuted : c.textPrimary);
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${DateFormat('EEEE d MMMM').format(date)}${isOff ? ', no classes' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(EwuRadius.control),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? c.accent.withValues(alpha: 0.12) : null,
            borderRadius: BorderRadius.circular(EwuRadius.control),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(DateFormat('E').format(date), style: EwuText.caption(isToday ? c.accent : c.textMuted)),
                Text('${date.day}', style: EwuText.headline(fg, tabular: true)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClassCell extends StatelessWidget {
  final ScheduleItem item;
  final VoidCallback onTap;
  const _ClassCell({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final m = RegExp(r'^([A-Za-z]+)\s*(.*)$').firstMatch(item.courseCode);
    final off = item.isCancelled;
    final fg = off ? c.textMuted : c.accent;
    final line = off ? TextDecoration.lineThrough : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(1.5, 0, 1.5, 3),
      child: Semantics(
        button: true,
        label: '${item.courseName}, ${item.startTime}${off ? ', cancelled' : ''}',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(EwuRadius.chip),
          child: Ink(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            decoration: BoxDecoration(
              color: off ? c.textPrimary.withValues(alpha: 0.05) : c.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(EwuRadius.chip),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(m?.group(1) ?? item.courseCode, style: EwuText.caption(fg).copyWith(decoration: line)),
                  if ((m?.group(2) ?? '').isNotEmpty)
                    Text(m!.group(2)!, style: EwuText.label(fg, weight: FontWeight.w700).copyWith(decoration: line)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
