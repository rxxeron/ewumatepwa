import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/constants/onboarding_steps.dart';
import '../../../core/services/tutorial_service.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/animated_progress_ring.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';
import '../../../core/widgets/ewu_campus.dart';

/// Full-screen premium Welcome Tour shown once after first login.
/// Introduces every major feature of EWUmate before the user lands on the dashboard.
class WelcomeTourScreen extends StatefulWidget {
  /// True as a step of the onboarding stepper, which owns the background.
  final bool embedded;

  /// Called once the tour is finished or skipped (after it is marked seen).
  final VoidCallback onDone;
  const WelcomeTourScreen({super.key, required this.onDone, this.embedded = false});

  @override
  State<WelcomeTourScreen> createState() => _WelcomeTourScreenState();
}

class _WelcomeTourScreenState extends State<WelcomeTourScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  List<OnboardingStep> get _steps => OnboardingSteps.welcomeTour;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeTour() async {
    await TutorialService().markAsSeen(OnboardingSteps.welcomeTourKey);
    TutorialService.touredThisSession = true;
    if (mounted) widget.onDone();
  }

  void _nextPage() {
    if (_currentStep < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _completeTour();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final last = _currentStep == _steps.length - 1;
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: EwuSpace.xs),
                child: TextButton(
                  onPressed: _completeTour,
                  child: Text('Skip', style: EwuText.body(c.textSecondary, weight: FontWeight.w600)),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (i) => setState(() => _currentStep = i),
                itemCount: _steps.length,
                itemBuilder: (context, i) => _TourPage(step: _steps[i], index: i),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    label: 'Page ${_currentStep + 1} of ${_steps.length}',
                    child: Row(
                      children: [
                        for (var i = 0; i < _steps.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              height: 4,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                color: i <= _currentStep ? c.accent : c.borderSubtle,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: EwuSpace.sm),
                  EwuPillButton(label: last ? 'Start' : 'Next', height: 52, onPressed: _nextPage),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One idea: a picture, a short title, one sentence.
class _TourPage extends StatelessWidget {
  final OnboardingStep step;
  final int index;
  const _TourPage({required this.step, required this.index});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: EwuSpace.lg),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: SizedBox(
                  height: 250,
                  child: Center(
                    child: switch (index) {
                      0 => const EwuCampus(width: 330, expandable: true),
                      1 => const Column(mainAxisSize: MainAxisSize.min, children: [_SampleClass()]),
                      _ => Icon(step.icon, size: 96, color: c.accent),
                    },
                  ),
                ),
              ),
              const SizedBox(height: EwuSpace.lg),
              Text(step.title, style: EwuText.display(c.textPrimary)),
              const SizedBox(height: EwuSpace.sm),
              Text(step.description, style: EwuText.body(c.textSecondary).copyWith(fontSize: 16)),
              const SizedBox(height: EwuSpace.xl),
            ],
          ),
        ),
      ),
    );
  }
}

/// How the next class looks on Home, with a made-up class.
class _SampleClass extends StatelessWidget {
  const _SampleClass();

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return EwuSurfaceCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Next class', style: EwuText.label(c.accent)),
                const SizedBox(height: EwuSpace.xxs),
                Text('Digital Electronics', style: EwuText.title(c.textPrimary)),
                const SizedBox(height: EwuSpace.xxs),
                Text('10:10 to 12:10\nRoom 534', style: EwuText.body(c.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: EwuSpace.sm),
          Stack(
            alignment: Alignment.center,
            children: [
              const AnimatedProgressRing(progress: 0.66, size: 88, strokeWidth: 6),
              SizedBox(
                width: 66,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      Text('40 min', style: EwuText.headline(c.textPrimary).copyWith(fontSize: 15)),
                      Text('starts in', style: EwuText.caption(c.textSecondary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
