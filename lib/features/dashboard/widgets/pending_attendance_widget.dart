import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';

/// Compact, non-intrusive pending attendance card shown on the Dashboard.
class PendingAttendanceWidget extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final bool isSaving;
  final void Function(Map<String, dynamic> item, String status) onMarkSingle;
  final void Function(List<Map<String, dynamic>> items, String status) onMarkMultiple;

  const PendingAttendanceWidget({
    super.key,
    required this.items,
    required this.isSaving,
    required this.onMarkSingle,
    required this.onMarkMultiple,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final colors = context.ewuColors;

    return EwuSurfaceCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(EwuSpace.md, EwuSpace.sm, EwuSpace.xs, EwuSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Were you in class?', style: EwuText.headline(colors.textPrimary))),
              if (items.length > 1)
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          onMarkMultiple(items, 'joined');
                        },
                  child: Text('Yes, all ${items.length}'),
                ),
            ],
          ),
          if (isSaving)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            )
          else
            ...items.take(3).map((it) {
              final code = it['course_code'] ?? 'Unknown';
              final sessionType = it['session_type'] ?? 'Theory';
              final dt = it['date'] as DateTime? ?? 
                  (it['dateStr'] != null ? DateTime.tryParse(it['dateStr'].toString()) : null) ?? 
                  DateTime.now();
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final classDate = DateTime(dt.year, dt.month, dt.day);
              final String dateDisplay;
              if (classDate == today) {
                dateDisplay = 'Today';
              } else if (classDate == today.subtract(const Duration(days: 1))) {
                dateDisplay = 'Yesterday';
              } else {
                dateDisplay = DateFormat('EEE, MMM d').format(dt);
              }

              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$code', style: EwuText.body(colors.textPrimary, weight: FontWeight.w600)),
                        Text(
                          sessionType == 'Lab' ? '$dateDisplay, lab' : dateDisplay,
                          style: EwuText.label(colors.textSecondary, weight: FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Missed $code',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onMarkSingle(it, 'missed');
                    },
                    icon: Icon(Icons.close_rounded, color: colors.textSecondary),
                  ),
                  IconButton(
                    tooltip: 'Attended $code',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onMarkSingle(it, 'joined');
                    },
                    icon: Icon(Icons.check_rounded, color: colors.accent),
                  ),
                ],
              );
            }),
          if (items.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: EwuSpace.xxs),
              child: Text(
                'and ${items.length - 3} more',
                style: EwuText.label(colors.textSecondary, weight: FontWeight.w400),
              ),
            ),
        ],
      ),
    );
  }
}
