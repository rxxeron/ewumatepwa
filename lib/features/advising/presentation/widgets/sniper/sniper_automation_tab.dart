import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_group.dart';
import '../../../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../advising_run.dart';

/// When to register and whether the server does it for the student.
class SniperAutomationTab extends StatelessWidget {
  /// Time left until [start]; null when no time is chosen or it has passed.
  final ValueListenable<Duration?> left;
  final DateTime? start;

  /// The server is waiting for [start].
  final bool armed;
  final int choices;
  final bool clash;
  final bool busy;
  final ValueChanged<bool> onArm;
  final VoidCallback onPickTime;
  final VoidCallback onSeeChoices;
  final VoidCallback onSave;
  final VoidCallback onStartNow;

  const SniperAutomationTab({
    super.key,
    required this.left,
    required this.start,
    required this.armed,
    required this.choices,
    required this.clash,
    required this.busy,
    required this.onArm,
    required this.onPickTime,
    required this.onSeeChoices,
    required this.onSave,
    required this.onStartNow,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final t = start;
    Widget link(String text, VoidCallback? onTap) =>
        TextButton(onPressed: onTap, child: Text(text, style: EwuText.body(c.accent, weight: FontWeight.w600)));

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.md, EwuSpace.lg, EwuSpace.md),
            children: [
              if (t != null)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(EwuRadius.card)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your advising starts in', style: EwuText.label(c.onAccent)),
                      ValueListenableBuilder(
                        valueListenable: left,
                        builder: (_, value, __) => FittedBox(
                          child: Text(value == null ? 'Now' : countdownText(value),
                              style: EwuText.display(c.onAccent, tabular: true).copyWith(fontSize: 38)),
                        ),
                      ),
                      Text(DateFormat('EEEE d MMMM, h:mm a').format(t), style: EwuText.body(c.onAccent)),
                    ],
                  ),
                )
              else
                EwuSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('When does your advising start?', style: EwuText.headline(c.textPrimary)),
                      const SizedBox(height: EwuSpace.xxs),
                      Text('Use the date and time in the university\u2019s advising notice.', style: EwuText.body(c.textSecondary)),
                      const SizedBox(height: EwuSpace.sm),
                      EwuPillButton(label: 'Set start time', height: 48, onPressed: busy ? null : onPickTime),
                    ],
                  ),
                ),
              const SizedBox(height: EwuSpace.sm),
              EwuGroup(
                children: [
                  EwuRow(
                    title: 'Register for me',
                    subtitle: 'We start at your time and try your choices in order. If it takes too long, we notify you.',
                    trailing: Switch(value: armed, onChanged: busy || choices == 0 ? null : onArm),
                  ),
                  if (t != null)
                    EwuRow(
                      title: 'Start time',
                      subtitle: DateFormat('EEE d MMM, h:mm a').format(t),
                      trailing: link('Change', busy ? null : onPickTime),
                    ),
                  EwuRow(
                    title: 'Choices',
                    subtitle: choices == 0
                        ? 'Pick sections in Faculty List first'
                        : clash
                            ? 'Your picks clash'
                            : '$choices ready, none clash',
                    trailing: choices == 0 ? null : link('See them', onSeeChoices),
                  ),
                ],
              ),
              const SizedBox(height: EwuSpace.sm),
              EwuSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Or do it yourself', style: EwuText.body(c.textPrimary, weight: FontWeight.w600)),
                    const SizedBox(height: EwuSpace.xxs),
                    Text('Start now and watch the portal\u2019s answers here.', style: EwuText.body(c.textSecondary)),
                    const SizedBox(height: EwuSpace.sm),
                    EwuPillButton(
                      label: 'Start now',
                      icon: Icons.play_arrow_rounded,
                      height: 48,
                      variant: EwuButtonVariant.secondary,
                      onPressed: busy || choices == 0 ? null : onStartNow,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EwuSpace.sm),
              Text('To register for you, we keep your student ID and your password, encrypted, on our server.',
                  style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
          child: SizedBox(
            width: double.infinity,
            child: EwuPillButton(
              label: armed ? 'Plan saved' : 'Save plan',
              height: 52,
              isLoading: busy,
              onPressed: busy || armed || choices == 0 ? null : onSave,
            ),
          ),
        ),
      ],
    );
  }
}
