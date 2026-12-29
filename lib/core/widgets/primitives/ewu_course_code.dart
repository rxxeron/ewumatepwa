import 'package:flutter/material.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';

/// "ICE217" as a small ICE above a bold 217, so a list of courses is quick to scan.
class EwuCourseCode extends StatelessWidget {
  final String code;
  const EwuCourseCode(this.code, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final m = RegExp(r'^([A-Za-z]+)\s*(.+)$').firstMatch(code);
    return Semantics(
      label: code,
      excludeSemantics: true,
      child: SizedBox(
        width: MediaQuery.textScalerOf(context).scale(46).clamp(46, 72),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m?.group(1) ?? '', style: EwuText.caption(c.textSecondary)),
              Text(m?.group(2) ?? code, style: EwuText.headline(c.textPrimary, tabular: true).copyWith(fontSize: 16, height: 1.15)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks one of a few courses: small tiles in a line that scrolls.
class EwuCoursePicker extends StatelessWidget {
  final List<String> codes;
  final String? selected;
  final ValueChanged<String> onSelected;
  final EdgeInsets padding;
  const EwuCoursePicker({
    super.key,
    required this.codes,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          children: [
            for (final (i, code) in codes.indexed) ...[
              if (i > 0) const SizedBox(width: EwuSpace.xs),
              () {
                final on = code == selected;
                final m = RegExp(r'^([A-Za-z]+)\s*(\d.*)$').firstMatch(code);
                return Semantics(
                  button: true,
                  selected: on,
                  label: code,
                  excludeSemantics: true,
                  child: Material(
                    color: on ? c.accent : c.surfaceRaised,
                    borderRadius: BorderRadius.circular(EwuRadius.control),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelected(code),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (m != null) Text(m.group(1)!, style: EwuText.caption(on ? c.onAccent : c.textSecondary)),
                              Text(m?.group(2) ?? code,
                                  style: EwuText.headline(on ? c.onAccent : c.textPrimary, tabular: true)
                                      .copyWith(fontSize: 16, height: 1.15)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }(),
            ],
          ],
        ),
      ),
    );
  }
}
