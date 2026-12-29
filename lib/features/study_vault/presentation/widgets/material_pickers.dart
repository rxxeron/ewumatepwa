import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/repositories/academic_data_repository.dart';
import '../../../../core/widgets/primitives/ewu_picker.dart';

/// Picks a course from the catalog on the phone.
Future<String?> pickCourse(BuildContext context, WidgetRef ref, {String? selected}) async {
  final rows = await ref.read(academicDataRepositoryProvider).courseMetadata();
  if (!context.mounted) return null;
  final options = [
    for (final r in rows)
      if ('${r['code'] ?? ''}'.isNotEmpty)
        EwuOption('${r['code']}', '${r['code']}', subtitle: '${r['name'] ?? ''}', also: '${r['equivalent_code'] ?? ''}'),
  ]..sort((a, b) => a.title.compareTo(b.title));
  return showEwuPicker<String>(context, title: 'Course', hint: 'Code or name', options: options, selected: selected);
}

/// Picks a teacher by initials. With [allowOther], initials that are not in the
/// directory can be typed.
Future<String?> pickTeacher(BuildContext context, WidgetRef ref, {String? selected, bool allowOther = false}) async {
  final rows = await ref.read(academicDataRepositoryProvider).facultyMaster();
  if (!context.mounted) return null;
  final seen = <String>{};
  final options = <EwuOption<String>>[];
  for (final r in rows) {
    final initials = '${r['short_name'] ?? ''}'.trim();
    if (initials.isEmpty || !seen.add(initials)) continue;
    options.add(EwuOption(initials, '${r['full_name'] ?? initials}', subtitle: initials));
  }
  options.sort((a, b) => a.title.compareTo(b.title));
  return showEwuPicker<String>(
    context,
    title: 'Teacher',
    hint: 'Name or initials',
    options: options,
    selected: selected,
    typed: allowOther ? (text) => text.toUpperCase() : null,
  );
}
