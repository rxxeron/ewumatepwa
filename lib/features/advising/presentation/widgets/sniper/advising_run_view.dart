import 'package:flutter/material.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../advising_run.dart';

/// Registration as it happens: each course, and what the portal answered.
class AdvisingRunView extends StatefulWidget {
  final List<RunCourse> courses;

  /// Course names by code.
  final Map<String, String> names;
  final String state;
  final List<String> log;

  /// Something to say when the run itself could not start.
  final String? problem;
  final bool stopping;
  final VoidCallback onStop;
  final VoidCallback onClose;
  const AdvisingRunView({
    super.key,
    required this.courses,
    required this.names,
    required this.state,
    required this.log,
    required this.onStop,
    required this.onClose,
    this.problem,
    this.stopping = false,
  });

  @override
  State<AdvisingRunView> createState() => _AdvisingRunViewState();
}

class _AdvisingRunViewState extends State<AdvisingRunView> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final done = widget.courses.where((r) => r.step == RunStep.done).length;
    final total = widget.courses.length;
    final over = finishedStates.contains(widget.state);
    final log = readableLog(widget.log);
    final text = widget.problem ??
        switch (widget.state) {
          'COMPLETED' => 'Everything is registered. Check it once in the portal.',
          'CANCELLED' => 'You stopped it. Courses that were added stay added.',
          'FAILED' || 'DISARMED' => 'We could not add every course. Please finish the rest in the portal.',
          _ => 'Keep the app open if you can. We also carry on in the background.',
        };

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
            children: [
              Semantics(
                liveRegion: true,
                child: Text('$done of $total ${total == 1 ? 'course' : 'courses'} done', style: EwuText.display(c.textPrimary)),
              ),
              const SizedBox(height: EwuSpace.xxs),
              Text(text, style: EwuText.body(widget.problem == null ? c.textSecondary : c.error)),
              const SizedBox(height: EwuSpace.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  minHeight: 10,
                  color: c.success,
                  backgroundColor: c.surfaceRaised,
                ),
              ),
              const SizedBox(height: EwuSpace.md),
              EwuGroup(
                children: [
                  for (final r in widget.courses)
                    () {
                      final (color, icon) = switch (r.step) {
                        RunStep.done => (c.success, Icons.check_circle_rounded),
                        RunStep.trying => (c.warning, Icons.sync_rounded),
                        RunStep.next => (c.textSecondary, Icons.hourglass_empty_rounded),
                        RunStep.failed => (c.error, Icons.cancel_outlined),
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            EwuCourseCode(r.code),
                            const SizedBox(width: EwuSpace.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(widget.names[r.code] ?? r.code,
                                      style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                                  Text(r.text, style: EwuText.label(color, weight: FontWeight.w400)),
                                ],
                              ),
                            ),
                            const SizedBox(width: EwuSpace.sm),
                            Icon(icon, color: color, size: 24),
                          ],
                        ),
                      );
                    }(),
                ],
              ),
              if (log.isNotEmpty) ...[
                const SizedBox(height: EwuSpace.sm),
                Material(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(EwuRadius.card),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EwuRow(
                        title: 'What the portal said',
                        onTap: () => setState(() => _open = !_open),
                        trailing: Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.textSecondary),
                      ),
                      if (_open)
                        for (final l in log)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.time, style: EwuText.label(c.textSecondary, weight: FontWeight.w400, tabular: true)),
                                const SizedBox(width: EwuSpace.md),
                                Expanded(child: Text(l.text, style: EwuText.label(c.textPrimary, weight: FontWeight.w400))),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
          child: SizedBox(
            width: double.infinity,
            child: over || widget.problem != null
                ? EwuPillButton(label: 'Back to my plan', height: 52, onPressed: widget.onClose)
                : EwuPillButton(
                    label: 'Stop registering',
                    height: 52,
                    variant: EwuButtonVariant.danger,
                    isLoading: widget.stopping,
                    onPressed: widget.stopping ? null : widget.onStop,
                  ),
          ),
        ),
      ],
    );
  }
}
