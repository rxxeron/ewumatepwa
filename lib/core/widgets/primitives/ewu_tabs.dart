import 'package:flutter/material.dart';

/// Page tabs that share the width, or scroll when the names would be cut off.
TabBar ewuTabBar(BuildContext context, TabController controller, List<String> names) {
  final size = MediaQuery.textScalerOf(context).scale(14);
  final width = MediaQuery.sizeOf(context).width / names.length;
  final longest = names.fold(0, (n, s) => s.length > n ? s.length : n);
  final scrolls = size > 16 || longest * size * 0.56 + 12 > width;
  return TabBar(
    controller: controller,
    isScrollable: scrolls,
    tabAlignment: scrolls ? TabAlignment.start : null,
    labelPadding: EdgeInsets.symmetric(horizontal: scrolls ? 14 : 4),
    tabs: [for (final n in names) Tab(text: n)],
  );
}
