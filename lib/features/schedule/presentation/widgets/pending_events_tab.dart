import 'package:flutter/material.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../../core/widgets/primitives/ewu_surface_card.dart';

class PendingEventsTab extends StatelessWidget {
  final List<Map<String, dynamic>> pendingActions;
  final void Function(Map<String, dynamic> action) onRevert;
  final void Function(Map<String, dynamic> action) onMakeup;

  const PendingEventsTab({
    super.key,
    required this.pendingActions,
    required this.onRevert,
    required this.onMakeup,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;

    if (pendingActions.isEmpty) {
      return const EwuEmptyState(
        icon: Icons.done_all_rounded,
        title: 'Everything is on schedule',
        subtitle: 'Cancelled classes wait here until you set a makeup.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: pendingActions.length,
      itemBuilder: (ctx, idx) {
        final action = pendingActions[idx];
        final dateStr = action['date']?.toString() ?? 'Pending Date';
        final code = action['course_code']?.toString() ?? 'Unknown';

        return EwuSurfaceCard(
          margin: const EdgeInsets.only(bottom: EwuSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(code, style: EwuText.body(colors.textPrimary, weight: FontWeight.w600)),
              Text('Was on $dateStr', style: EwuText.label(colors.textSecondary, weight: FontWeight.w400)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: EwuPillButton(
                      label: 'Set makeup',
                      onPressed: () => onMakeup(action),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  const SizedBox(width: EwuSpace.sm),
                  Expanded(
                    child: EwuPillButton(
                      label: 'Not cancelled',
                      onPressed: () => onRevert(action),
                      variant: EwuButtonVariant.secondary,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
