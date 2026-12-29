import 'package:flutter/material.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/ewumate_app_bar.dart';
import '../../../../../core/widgets/glass_kit.dart';
import '../../../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../../../core/widgets/primitives/ewu_pill_button.dart';
import 'sniper_combinations.dart';

/// The ways to fit the picked sections in one week, best first. Closes with
/// true when the student wants to use them.
class AdvisingChoicesPage extends StatelessWidget {
  final List<Map<String, dynamic>> choices;
  const AdvisingChoicesPage(this.choices, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final clash = choices.isNotEmpty && choices.first['has_clash'] == true;
    final n = choices.length;
    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'Advising', showBack: true),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
                itemCount: n + 1,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: EwuSpace.md),
                      child: Text(
                        clash
                            ? 'Every way to fit your picks has a clash. Pick one more section for a course to avoid it.'
                            : '$n ${n == 1 ? 'way' : 'ways'} to fit your picks. The best match for your order comes first.',
                        style: EwuText.body(clash ? c.error : c.textSecondary),
                      ),
                    );
                  }
                  return _Choice(choices[i - 1], number: i);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
              child: SizedBox(
                width: double.infinity,
                child: EwuPillButton(label: 'Use this order', height: 52, onPressed: () => Navigator.pop(context, true)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final Map<String, dynamic> choice;
  final int number;
  const _Choice(this.choice, {required this.number});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final clash = choice['has_clash'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        border: number == 1 && !clash ? Border.all(color: c.accent, width: 2) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Choice $number', style: EwuText.headline(c.textPrimary))),
              Text(clash ? 'Clash' : 'No clash', style: EwuText.label(clash ? c.error : c.success, weight: FontWeight.w500)),
            ],
          ),
          for (final course in choice['courses'] as List)
            Padding(
              padding: const EdgeInsets.only(top: EwuSpace.sm),
              child: Row(
                children: [
                  EwuCourseCode('${course['course_code']}'),
                  const SizedBox(width: EwuSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Section ${course['section']}, ${course['faculty']}',
                            style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                        Text(friendlyTiming('${course['timing'] ?? ''}'),
                            style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
