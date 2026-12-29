import 'package:flutter/material.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/utils/time_utils.dart';
import '../../../../core/widgets/animated_progress_ring.dart';
import '../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../dashboard/dashboard_logic.dart';

/// Where a class stands relative to now, for the highlighted tile.
class ClassCountdown {
  final bool isOngoing;
  final bool isOver;
  final String number;
  final String unit;
  final double progress;
  const ClassCountdown({
    required this.isOngoing,
    required this.isOver,
    required this.number,
    required this.unit,
    required this.progress,
  });

  /// [isToday] false means the class is on [targetDate] (tomorrow by default).
  factory ClassCountdown.of(ScheduleItem item, {required DateTime now, bool isToday = true, DateTime? targetDate}) {
    final current = now.hour * 60 + now.minute;
    final start = TimeUtils.parseTime(item.startTime);
    final end = TimeUtils.parseTime(item.endTime);
    if (isToday) {
      if (current < start) {
        final diff = start - current;
        return ClassCountdown(
          isOngoing: false,
          isOver: false,
          number: diff >= 60 ? '${diff ~/ 60}h ${diff % 60}m' : '$diff',
          unit: diff >= 60 ? 'starts in' : 'min\nstarts in',
          progress: (1.0 - diff / 60.0).clamp(0.08, 1.0),
        );
      }
      if (current <= end) {
        final total = end - start > 0 ? end - start : 90;
        final left = end - current;
        return ClassCountdown(
          isOngoing: true,
          isOver: false,
          number: '$left',
          unit: 'min\nremaining',
          progress: (1.0 - left / total).clamp(0.08, 1.0),
        );
      }
      return const ClassCountdown(isOngoing: false, isOver: true, number: '0', unit: 'completed', progress: 1.0);
    }
    final day = targetDate ?? now.add(const Duration(days: 1));
    final diff = DateTime(day.year, day.month, day.day, start ~/ 60, start % 60).difference(now);
    if (diff.inHours >= 1) {
      return ClassCountdown(
        isOngoing: false,
        isOver: false,
        number: '${diff.inHours}h',
        unit: '${diff.inMinutes % 60}m\nstarts in',
        progress: 0.35,
      );
    }
    if (diff.inMinutes > 0) {
      return ClassCountdown(
        isOngoing: false,
        isOver: false,
        number: '${diff.inMinutes}',
        unit: 'min\nstarts in',
        progress: (1.0 - diff.inMinutes / 60.0).clamp(0.08, 1.0),
      );
    }
    return ClassCountdown(isOngoing: false, isOver: false, number: item.startTime, unit: 'upcoming', progress: 0.5);
  }
}

/// The one way a class session is drawn, on the dashboard and in the
/// schedule screen. The plain tile lists a session (with an optional
/// [trailing] action); [ClassSessionTile.highlight] is the larger "next
/// class" card with a countdown and actions.
class ClassSessionTile extends StatelessWidget {
  final ScheduleItem item;
  final Widget? trailing;
  final bool highlight;
  final bool isToday;
  final DateTime? targetDate;
  final VoidCallback? onMarkAttendance;
  final VoidCallback? onOpenDetails;

  const ClassSessionTile({super.key, required this.item, this.trailing})
      : highlight = false,
        isToday = true,
        targetDate = null,
        onMarkAttendance = null,
        onOpenDetails = null;

  const ClassSessionTile.highlight({
    super.key,
    required this.item,
    required this.onMarkAttendance,
    required this.onOpenDetails,
    this.isToday = true,
    this.targetDate,
  })  : highlight = true,
        trailing = null;

  /// Shown at the end of the row only when a session is not an ordinary one.
  static (Color, String)? statusOf(BuildContext context, ScheduleItem item) {
    final colors = context.ewuColors;
    if (item.isCancelled) return (colors.error, 'Cancelled');
    if (item.isMakeup) return (colors.accent, 'Makeup');
    return null;
  }

  static String nameOf(ScheduleItem item) => item.courseName.isNotEmpty ? item.courseName : item.courseCode;

  static String placeOf(ScheduleItem item) {
    final room = 'Room ${item.room.isNotEmpty ? item.room : 'TBA'}';
    return item.sessionType == 'Lab' ? 'Lab, ${room.toLowerCase()}' : room;
  }

  @override
  Widget build(BuildContext context) {
    if (highlight) {
      if (item.isCancelled) return const SizedBox.shrink();
      return _HighlightTile(this);
    }
    return _ListTile(this);
  }
}

class _ListTile extends StatelessWidget {
  final ClassSessionTile tile;
  const _ListTile(this.tile);

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final item = tile.item;
    final status = ClassSessionTile.statusOf(context, item);
    final strike = item.isCancelled ? TextDecoration.lineThrough : null;

    return EwuSurfaceCard(
      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
      child: Row(
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(58).clamp(58, 90),
            child: Semantics(
              label: '${item.startTime} to ${item.endTime}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    TimeUtils.extractTimeNumber(item.startTime),
                    style: EwuText.headline(colors.textPrimary, tabular: true).copyWith(fontSize: 16),
                  ),
                  Text(TimeUtils.extractTimeNumber(item.endTime), style: EwuText.label(colors.textMuted, weight: FontWeight.w400, tabular: true)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ClassSessionTile.nameOf(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: EwuText.body(colors.textPrimary, weight: FontWeight.w600)
                      .copyWith(height: 1.3, decoration: strike),
                ),
                const SizedBox(height: 2),
                Text(
                  ClassSessionTile.placeOf(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EwuText.label(colors.textSecondary, weight: FontWeight.w400),
                ),
              ],
            ),
          ),
          if (status != null) ...[
            const SizedBox(width: EwuSpace.xs),
            Text(status.$2, style: EwuText.label(status.$1, weight: FontWeight.w500)),
          ],
          if (tile.trailing != null) ...[const SizedBox(width: EwuSpace.xxs), tile.trailing!],
        ],
      ),
    );
  }
}

class _HighlightTile extends StatelessWidget {
  final ClassSessionTile tile;
  const _HighlightTile(this.tile);

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final item = tile.item;
    final cd = ClassCountdown.of(item, now: DateTime.now(), isToday: tile.isToday, targetDate: tile.targetDate);
    final canMark = cd.isOngoing || cd.isOver;

    return EwuSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cd.isOngoing ? 'Happening now' : (tile.isToday ? 'Next class' : 'Next class tomorrow'),
                      style: EwuText.label(colors.accent, weight: FontWeight.w400),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ClassSessionTile.nameOf(item),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: EwuText.title(colors.textPrimary),
                    ),
                    const SizedBox(height: EwuSpace.xxs),
                    Text('${item.startTime} to ${item.endTime}', style: EwuText.body(colors.textSecondary)),
                    Text(ClassSessionTile.placeOf(item), style: EwuText.body(colors.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(width: EwuSpace.sm),
              Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedProgressRing(progress: cd.progress, size: 88, strokeWidth: 6),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(cd.number, style: EwuText.headline(colors.textPrimary, tabular: true)),
                    Text(cd.unit,
                        textAlign: TextAlign.center,
                        style: EwuText.caption(colors.textSecondary).copyWith(height: 1.15)),
                  ]),
                ],
              ),
            ],
          ),
          const SizedBox(height: EwuSpace.md),
          Row(children: [
            Expanded(
              child: EwuPillButton(
                label: canMark ? 'Mark attendance' : 'View details',
                onPressed: canMark ? tile.onMarkAttendance : tile.onOpenDetails,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
            const SizedBox(width: EwuSpace.sm),
            Expanded(
              child: EwuPillButton(
                label: 'Open map',
                onPressed: tile.onOpenDetails,
                variant: EwuButtonVariant.secondary,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
