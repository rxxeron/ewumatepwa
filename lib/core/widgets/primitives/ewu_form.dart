import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';
import '../ewumate_app_bar.dart';
import '../glass_kit.dart';

/// A page with one job: content on top, its button at the bottom of the screen.
/// With the keyboard open, or large text, everything scrolls instead.
class EwuFormPage extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  /// The main button first, then quieter choices.
  final List<Widget> bottom;
  final VoidCallback? onBack;
  final List<Widget>? actions;
  final CrossAxisAlignment alignment;

  /// Inside a page that already has the background and the bar.
  final bool embedded;

  const EwuFormPage({
    super.key,
    this.title,
    required this.children,
    required this.bottom,
    this.onBack,
    this.actions,
    this.alignment = CrossAxisAlignment.stretch,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = title;
    return FullGradientScaffold(
      embedded: embedded,
      appBar: t == null ? null : EWUmateAppBar(title: t, showBack: true, onBack: onBack, actions: actions),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
                child: Column(
                  crossAxisAlignment: alignment,
                  children: [...children, const Spacer(), const SizedBox(height: EwuSpace.xl), ...bottom],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A form field with its name above it.
class EwuField extends StatelessWidget {
  final String label;

  /// Either a controller, or [initialValue] with [onChanged].
  final TextEditingController? controller;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final IconData? icon;
  final String? hint;
  final Widget? suffix;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? formatters;
  final String? Function(String?)? validator;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;

  const EwuField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.icon,
    this.hint,
    this.suffix,
    this.obscure = false,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.autofillHints,
    this.formatters,
    this.validator,
    this.action,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text(label, style: EwuText.label(c.textSecondary, weight: FontWeight.w500))),
          const SizedBox(height: 6),
          Semantics(
            label: label,
            child: TextFormField(
              controller: controller,
              initialValue: initialValue,
              onChanged: onChanged,
              obscureText: obscure,
              keyboardType: keyboardType,
              textCapitalization: capitalization,
              autofillHints: autofillHints,
              inputFormatters: formatters,
              validator: validator,
              textInputAction: action,
              onFieldSubmitted: onSubmitted,
              style: EwuText.body(c.textPrimary),
              decoration: InputDecoration(
                hintText: hint,
                prefixIcon: icon == null ? null : Icon(icon, size: 20),
                suffixIcon: suffix,
                errorMaxLines: 2,
                errorStyle: EwuText.label(c.error, weight: FontWeight.w400),
                errorBorder: _border(c.error, 1),
                focusedErrorBorder: _border(c.error, 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(EwuRadius.control),
        borderSide: BorderSide(color: color, width: width),
      );
}

/// A choice from a list, looking like [EwuField].
class EwuSelect<T> extends StatelessWidget {
  final String label;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T>? onChanged;
  final IconData? icon;
  final String? hint;
  final String? Function(T?)? validator;

  const EwuSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
    this.hint,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text(label, style: EwuText.label(c.textSecondary, weight: FontWeight.w500))),
          const SizedBox(height: 6),
          Semantics(
            label: label,
            child: DropdownButtonFormField<T>(
              // The form field only reads its first value, so a new one is a new field.
              key: ValueKey((label, value, items.length)),
              initialValue: items.containsKey(value) ? value : null,
              isExpanded: true,
              // Lets a long choice, or large text, be as tall as it needs.
              itemHeight: null,
              isDense: true,
              hint: hint == null ? null : Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: EwuText.body(c.textMuted)),
              icon: Icon(Icons.expand_more_rounded, size: 20, color: c.textSecondary),
              dropdownColor: c.surface,
              borderRadius: BorderRadius.circular(EwuRadius.control),
              style: EwuText.body(c.textPrimary),
              decoration: InputDecoration(prefixIcon: icon == null ? null : Icon(icon, size: 20)),
              selectedItemBuilder: (_) => [
                for (final text in items.values) Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
              items: [
                for (final e in items.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(e.value)),
                  ),
              ],
              validator: validator,
              onChanged: onChanged == null
                  ? null
                  : (v) {
                      if (v != null) onChanged!(v);
                    },
            ),
          ),
        ],
      ),
    );
  }
}

/// A field that opens something else: a date picker, a search page.
class EwuTapField extends StatelessWidget {
  final String label;
  final String? value;
  final String hint;
  final IconData? icon;
  final IconData? trailing;
  final VoidCallback? onTap;
  const EwuTapField({super.key, required this.label, required this.value, required this.hint, this.icon, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.md),
      child: Semantics(
        button: true,
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Text(label, style: EwuText.label(c.textSecondary, weight: FontWeight.w500))),
            const SizedBox(height: 6),
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(EwuRadius.control),
              child: InputDecorator(
                decoration: InputDecoration(
                  prefixIcon: icon == null ? null : Icon(icon, size: 20),
                  suffixIcon: trailing == null ? null : Icon(trailing, size: 20, color: c.textSecondary),
                ),
                child: Text(
                  value ?? hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EwuText.body(value == null ? c.textMuted : c.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How far along a form of a few pages is.
class EwuSteps extends StatelessWidget {
  final int step;
  final int of;
  const EwuSteps({super.key, required this.step, required this.of});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Step $step of $of',
        child: Row(
          children: [
            for (var i = 1; i <= of; i++) ...[
              if (i > 1) const SizedBox(width: EwuSpace.xs),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? context.ewuColors.accent : context.ewuColors.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

/// Two or three choices next to each other, one of them on.
class EwuSegments<T> extends StatelessWidget {
  final Map<T, String> items;
  final T selected;
  final ValueChanged<T> onSelected;
  const EwuSegments({super.key, required this.items, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Row(
      children: [
        for (final e in items.entries)
          Expanded(
            child: Semantics(
              button: true,
              selected: e.key == selected,
              child: Material(
                color: e.key == selected ? c.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(EwuRadius.control),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelected(e.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
                    child: Text(e.value,
                        textAlign: TextAlign.center,
                        style: EwuText.label(e.key == selected ? c.onAccent : c.textSecondary)),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Two fields side by side, or one under the other when there is no room.
class EwuFieldPair extends StatelessWidget {
  final Widget first;
  final Widget second;

  /// How wide the first is when the second counts as 2.
  final int firstFlex;
  const EwuFieldPair(this.first, this.second, {super.key, this.firstFlex = 2});

  @override
  // The screen's width, not a LayoutBuilder: EwuFormPage measures its content first.
  Widget build(BuildContext context) =>
      MediaQuery.sizeOf(context).width / MediaQuery.textScalerOf(context).scale(1) < 340
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [first, second])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: firstFlex, child: first),
                const SizedBox(width: EwuSpace.sm),
                Expanded(flex: 2, child: second),
              ],
            );
}

/// The card a group of fields sits on.
class EwuFieldCard extends StatelessWidget {
  final List<Widget> children;
  const EwuFieldCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        // Each field has its own space below, so less is needed here.
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        decoration: BoxDecoration(color: context.ewuColors.surface, borderRadius: BorderRadius.circular(EwuRadius.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// Shows or hides what is typed in a password field.
class EwuPasswordEye extends StatelessWidget {
  final bool visible;
  final VoidCallback onTap;
  const EwuPasswordEye({super.key, required this.visible, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: visible ? 'Hide password' : 'Show password',
        icon: Icon(visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            size: 20, color: context.ewuColors.textSecondary),
        onPressed: onTap,
      );
}

/// Six boxes for a code from an email. One real text field lies over them, so
/// pasting the code and the phone's own suggestion both work.
class EwuCodeField extends StatelessWidget {
  final TextEditingController controller;
  final String? Function(String?)? validator;
  const EwuCodeField({super.key, required this.controller, this.validator});

  static const length = 6;

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Stack(
      children: [
        ExcludeSemantics(
          child: ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => Row(
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) const SizedBox(width: EwuSpace.xs),
                  Expanded(
                    child: Container(
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(EwuRadius.control),
                        border: Border.all(
                          color: i == value.text.length ? c.accent : c.borderSubtle,
                          width: i == value.text.length ? 2 : 1,
                        ),
                      ),
                      child: FittedBox(
                        child: Text(i < value.text.length ? value.text[i] : '',
                            style: EwuText.title(c.textPrimary, tabular: true)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Semantics(
          label: '6-digit code',
          child: TextFormField(
            controller: controller,
            validator: validator,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
            showCursor: false,
            enableInteractiveSelection: true,
            style: const TextStyle(color: Colors.transparent, fontSize: 16, height: 1),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 21),
              errorStyle: EwuText.label(c.error, weight: FontWeight.w400),
            ),
          ),
        ),
      ],
    );
  }
}

/// "New here? Create an account": a question and the link that answers it.
class EwuLinkLine extends StatelessWidget {
  final String text;
  final String link;
  final VoidCallback? onTap;
  const EwuLinkLine({super.key, required this.text, required this.link, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: EwuText.body(c.textSecondary)),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(48, 48)),
          child: Text(link, style: EwuText.body(c.accent, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}
