import 'package:flutter/material.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';
import 'ewu_empty_state.dart';
import 'ewu_group.dart';
import 'ewu_search_field.dart';

/// One choice in [showEwuPicker].
class EwuOption<T> {
  final T value;
  final String title;
  final String? subtitle;

  /// Other words that find it.
  final String also;
  const EwuOption(this.value, this.title, {this.subtitle, this.also = ''});

  bool matches(String query) {
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s.\-]'), '');
    final q = plain(query);
    return q.isEmpty || plain(title).contains(q) || plain(subtitle ?? '').contains(q) || plain(also).contains(q);
  }
}

/// A sheet with a list to choose from, and a search box when it is long.
///
/// [typed] makes it possible to use what was typed when the list lacks it.
Future<T?> showEwuPicker<T>(
  BuildContext context, {
  required String title,
  required List<EwuOption<T>> options,
  String hint = 'Search',
  T? selected,
  T Function(String text)? typed,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.ewuColors.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _Picker<T>(title: title, options: options, hint: hint, selected: selected, typed: typed),
    );

class _Picker<T> extends StatefulWidget {
  final String title;
  final List<EwuOption<T>> options;
  final String hint;
  final T? selected;
  final T Function(String text)? typed;
  const _Picker({required this.title, required this.options, required this.hint, this.selected, this.typed});

  @override
  State<_Picker<T>> createState() => _PickerState<T>();
}

class _PickerState<T> extends State<_Picker<T>> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final long = widget.options.length > 12;
    final shown = [for (final o in widget.options) if (o.matches(_search.text)) o];
    final text = _search.text.trim();
    final own = widget.typed != null &&
        text.length > 1 &&
        !shown.any((o) => o.title.toLowerCase() == text.toLowerCase());

    Widget row(EwuOption<T> o) => EwuRow(
          title: o.title,
          subtitle: (o.subtitle ?? '').isEmpty ? null : o.subtitle,
          onTap: () => Navigator.pop(context, o.value),
          trailing: o.value == widget.selected ? Icon(Icons.check_rounded, color: c.accent) : null,
        );

    final head = <Widget>[
      const SizedBox(height: EwuSpace.sm),
      Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(2)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.sm),
        child: Align(alignment: Alignment.centerLeft, child: Text(widget.title, style: EwuText.title(c.textPrimary))),
      ),
    ];

    if (!long) {
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...head,
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xl),
              child: EwuGroup(children: [for (final o in shown) row(o)]),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: Column(
          children: [
            ...head,
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.sm),
              child: EwuSearchField(controller: _search, hint: widget.hint, onChanged: (_) => setState(() {})),
            ),
            Expanded(
              child: shown.isEmpty && !own
                  ? const SingleChildScrollView(
                      padding: EdgeInsets.all(EwuSpace.lg),
                      child: EwuEmptyState(
                          icon: Icons.search_off_rounded, title: 'Nothing found', subtitle: 'Try fewer letters.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xl),
                      itemCount: shown.length + (own ? 1 : 0),
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: EwuSpace.xs),
                        child: EwuGroup(
                          children: [
                            if (own && i == 0)
                              EwuRow(
                                icon: Icons.add_rounded,
                                iconColor: c.accent,
                                title: 'Use "$text"',
                                onTap: () => Navigator.pop(context, widget.typed!(text)),
                              )
                            else
                              row(shown[i - (own ? 1 : 0)]),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
