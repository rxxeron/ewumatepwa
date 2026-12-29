import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/primitives/ewu_empty_state.dart';

/// One searchable choice in [showReviewOptionPicker].
class ReviewOption {
  final String value;
  final String title;
  final String? leadingText;
  final String? badge;
  const ReviewOption({required this.value, required this.title, this.leadingText, this.badge});
}

/// The one searchable picker the review form uses for both course and
/// semester. Resolves to the chosen option, or null when dismissed.
Future<ReviewOption?> showReviewOptionPicker(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String hint,
  required List<ReviewOption> options,
  required String? selectedValue,
  required Color accent,
  IconData leadingIcon = Icons.calendar_today_rounded,
  bool autofocus = false,
}) {
  return showAppSheet<ReviewOption>(
    context,
    maxHeightFactor: 0.85,
    builder: (_) => _ReviewOptionPicker(
      title: title,
      subtitle: subtitle,
      hint: hint,
      options: options,
      selectedValue: selectedValue,
      accent: accent,
      leadingIcon: leadingIcon,
      autofocus: autofocus,
    ),
  );
}

class _ReviewOptionPicker extends StatefulWidget {
  final String title;
  final String subtitle;
  final String hint;
  final List<ReviewOption> options;
  final String? selectedValue;
  final Color accent;
  final IconData leadingIcon;
  final bool autofocus;

  const _ReviewOptionPicker({
    required this.title,
    required this.subtitle,
    required this.hint,
    required this.options,
    required this.selectedValue,
    required this.accent,
    required this.leadingIcon,
    required this.autofocus,
  });

  @override
  State<_ReviewOptionPicker> createState() => _ReviewOptionPickerState();
}

class _ReviewOptionPickerState extends State<_ReviewOptionPicker> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final accent = widget.accent;
    final filtered = _query.isEmpty
        ? widget.options
        : widget.options
            .where((o) => o.title.toLowerCase().contains(_query) || o.value.toLowerCase().contains(_query))
            .toList();
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.title,
                      style: GoogleFonts.sora(fontSize: 17, fontWeight: FontWeight.bold, color: colors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(widget.subtitle, style: GoogleFonts.inter(fontSize: 12, color: accent)),
                ]),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: colors.textMuted),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: TextField(
            controller: _search,
            autofocus: widget.autofocus,
            style: GoogleFonts.inter(color: colors.textPrimary, fontSize: 13),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: GoogleFonts.inter(color: colors.textMuted, fontSize: 12),
              prefixIcon: Icon(Icons.search_rounded, color: accent, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.clear_rounded, color: colors.textMuted, size: 18),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: colors.textPrimary.withValues(alpha: 0.05),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: border(colors.textPrimary.withValues(alpha: 0.1)),
              enabledBorder: border(colors.textPrimary.withValues(alpha: 0.1)),
              focusedBorder: border(accent),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Divider(height: 1, color: colors.borderSubtle),
        Flexible(
          child: filtered.isEmpty
              // Scrollable: with the keyboard open there is little room left.
              ? SingleChildScrollView(
                  child: EwuEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Nothing matches "$_query"',
                    accentColor: accent,
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) => _tile(context, filtered[i]),
                ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, ReviewOption o) {
    final colors = context.ewuColors;
    final accent = widget.accent;
    final selected = widget.selectedValue != null && widget.selectedValue!.toLowerCase() == o.value.toLowerCase();
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: selected ? accent.withValues(alpha: 0.1) : colors.textPrimary.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: selected ? accent.withValues(alpha: 0.4) : colors.textPrimary.withValues(alpha: 0.06)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () => Navigator.of(context).pop(o),
        leading: Container(
          padding: o.leadingText != null ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4) : const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected ? accent : accent.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: o.leadingText != null
              ? Text(o.leadingText!,
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: selected ? colors.bg : accent))
              : Icon(widget.leadingIcon, size: 16, color: selected ? colors.bg : accent),
        ),
        title: Row(children: [
          Flexible(
            child: Text(
              o.title,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          ),
          if (o.badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.success.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(o.badge!,
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: colors.success)),
            ),
          ],
        ]),
        trailing: selected ? Icon(Icons.check_circle_rounded, color: accent, size: 20) : null,
      ),
    );
  }
}
