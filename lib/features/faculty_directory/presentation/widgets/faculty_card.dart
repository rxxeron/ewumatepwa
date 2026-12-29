import 'package:flutter/material.dart';

import '../../../../core/models/faculty.dart';
import '../../../../core/theme/ewu_theme_extension.dart';
import '../../../../core/theme/ewu_tokens.dart';
import '../../../../core/widgets/storage_image.dart';

/// A teacher's photo, or their initials when there is none.
class FacultyAvatar extends StatelessWidget {
  final Faculty faculty;
  final double size;
  const FacultyAvatar(this.faculty, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Hero(
      tag: 'faculty_${faculty.id}',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentTint),
        clipBehavior: Clip.antiAlias,
        child: StorageImage(
          faculty.photoUrl,
          fallback: Center(
            child: Text(faculty.avatarInitials,
                textScaler: TextScaler.noScaling,
                style: EwuText.body(c.accent, weight: FontWeight.w600).copyWith(fontSize: size * 0.3)),
          ),
        ),
      ),
    );
  }
}

/// A teacher in the directory: name, department and what students rated them.
class FacultyCard extends StatelessWidget {
  final Faculty faculty;
  final ({double average, int count})? rating;
  final VoidCallback onTap;
  const FacultyCard({super.key, required this.faculty, required this.onTap, this.rating});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.sm),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                FacultyAvatar(faculty),
                const SizedBox(width: EwuSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(faculty.fullName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                      Text([faculty.shortName, faculty.department].where((s) => s.isNotEmpty).join(', '),
                          style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                    ],
                  ),
                ),
                if (rating != null)
                  Semantics(
                    label: 'Rated ${rating!.average.toStringAsFixed(1)} of 5 by ${rating!.count}',
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          const SizedBox(width: EwuSpace.xs),
                          Icon(Icons.star_rounded, size: 18, color: c.textSecondary),
                          const SizedBox(width: 4),
                          Text(rating!.average.toStringAsFixed(1),
                              style: EwuText.body(c.textPrimary, weight: FontWeight.w600)),
                          // One angry review must not look like everyone's opinion.
                          Text(' (${rating!.count})', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
