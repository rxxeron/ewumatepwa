import 'package:flutter/material.dart';

import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';

/// Seats in a section, from either "enrolled/total" or an explicit count.
class SectionSeats {
  final int? left;
  final int? total;
  const SectionSeats({this.left, this.total});

  /// Parses the "enrolled/total" capacity string; anything else gives no seat
  /// info. A total of 0 ("0/0" is the fallback for a missing capacity) is
  /// unknown, not full.
  factory SectionSeats.fromCapacity(String capacity) {
    final parts = capacity.split('/');
    if (parts.length != 2) return const SectionSeats();
    final enrolled = int.tryParse(parts[0].trim());
    final total = int.tryParse(parts[1].trim());
    if (enrolled == null || total == null || total <= 0) return const SectionSeats();
    return SectionSeats(left: total - enrolled < 0 ? 0 : total - enrolled, total: total);
  }

  bool get known => left != null;
  bool get isFull => left != null && left! <= 0;
  String get text => isFull ? 'Full' : '$left ${left == 1 ? 'seat' : 'seats'}';
}

/// One section in a list: number and teacher, times, seats left, and what a
/// tap does. Used by the Course Browser and Advising.
class SectionTile extends StatelessWidget {
  final String section;
  final String? faculty;
  final List<String> times;
  final SectionSeats seats;
  final String? conflictWith;
  final bool selected;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  const SectionTile({
    super.key,
    required this.section,
    required this.times,
    this.faculty,
    this.seats = const SectionSeats(),
    this.conflictWith,
    this.selected = false,
    this.leading,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: EwuSpace.sm)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text([section.isEmpty ? 'Section' : 'Section $section', if ((faculty ?? '').isNotEmpty) faculty!].join(', '),
                        style: EwuText.body(c.textPrimary, weight: FontWeight.w500).copyWith(height: 1.3)),
                    for (final t in times) Text(t, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                    if (conflictWith != null)
                      Text('Clashes with $conflictWith', style: EwuText.label(c.error, weight: FontWeight.w500)),
                  ],
                ),
              ),
              if (seats.known) ...[
                const SizedBox(width: EwuSpace.xs),
                Text(seats.text,
                    style: EwuText.label(
                        seats.isFull
                            ? c.error
                            : seats.left! <= 5
                                ? c.warning
                                : c.success,
                        weight: FontWeight.w500)),
              ],
              if (trailing != null) ...[const SizedBox(width: EwuSpace.xxs), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}
