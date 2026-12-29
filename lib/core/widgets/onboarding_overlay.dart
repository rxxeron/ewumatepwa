import 'package:flutter/material.dart';
import 'primitives/ewu_pill_button.dart';
import '../services/tutorial_service.dart';
import '../theme/ewu_theme_extension.dart';
import '../theme/ewu_tokens.dart';

class OnboardingOverlay extends StatelessWidget {
  final String featureKey;
  final List<OnboardingStep> steps;
  final VoidCallback? onComplete;

  const OnboardingOverlay({
    super.key,
    required this.featureKey,
    required this.steps,
    this.onComplete,
  });

  /// Done when no tips are on screen, for pop-ups that must not cover them.
  static Future<void> get closed => _open ?? Future.value();
  static Future<void>? _open;

  /// Tips being shown now: a screen that redraws must not stack a second copy.
  static final _showing = <String>{};

  /// One set of tips per visit, so opening each page once is not a row of pop-ups.
  static bool _shownThisSession = false;

  @visibleForTesting
  static void resetSession() {
    _shownThisSession = false;
    _showing.clear();
  }

  static void show({
    required BuildContext context,
    required String featureKey,
    required List<OnboardingStep> steps,
    VoidCallback? onComplete,
  }) async {
    if (TutorialService.touredThisSession || _shownThisSession) return;
    if (!_showing.add(featureKey)) return;
    try {
      if (await TutorialService().hasSeen(featureKey)) return;
      if (!context.mounted || _shownThisSession) return;
      _shownThisSession = true;

      await (_open = showModalBottomSheet<void>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
        builder: (context) => OnboardingOverlay(
          featureKey: featureKey,
          steps: steps,
          onComplete: onComplete,
        ),
      ));
    } finally {
      _showing.remove(featureKey);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _OnboardingDialogBody(
      featureKey: featureKey,
      steps: steps,
      onComplete: onComplete,
    );
  }
}

class _OnboardingDialogBody extends StatefulWidget {
  final String featureKey;
  final List<OnboardingStep> steps;
  final VoidCallback? onComplete;

  const _OnboardingDialogBody({
    required this.featureKey,
    required this.steps,
    this.onComplete,
  });

  @override
  State<_OnboardingDialogBody> createState() => _OnboardingDialogBodyState();
}

class _OnboardingDialogBodyState extends State<_OnboardingDialogBody> {
  int _currentStep = 0;
  bool _finished = false;

  /// Closes the dialog once: a second quick tap would close the screen under it.
  Future<void> _finish() async {
    if (_finished) return;
    _finished = true;
    await TutorialService().markAsSeen(widget.featureKey);
    if (!mounted) return;
    Navigator.pop(context);
    widget.onComplete?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final step = widget.steps[_currentStep];
    final last = _currentStep == widget.steps.length - 1;
    // The phone's back button counts as "skip", so the same tips do not come back.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xl, EwuSpace.lg, EwuSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(step.title, style: EwuText.title(colors.textPrimary)),
              if (widget.steps.length > 1) ...[
                const SizedBox(height: EwuSpace.xxs),
                Text('Tip ${_currentStep + 1} of ${widget.steps.length}',
                    style: EwuText.label(colors.textSecondary, weight: FontWeight.w400)),
              ],
              const SizedBox(height: EwuSpace.md),
              Text(step.description, style: EwuText.body(colors.textPrimary)),
              const SizedBox(height: EwuSpace.lg),
              Row(
                children: [
                  if (!last) ...[
                    Expanded(
                      child: EwuPillButton(label: 'Skip tips', variant: EwuButtonVariant.secondary, onPressed: _finish),
                    ),
                    const SizedBox(width: EwuSpace.sm),
                  ],
                  Expanded(
                    child: EwuPillButton(
                      label: last ? 'Got it!' : 'Next',
                      onPressed: () => last ? _finish() : setState(() => _currentStep++),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OnboardingStep {
  final String title;
  final String description;
  final IconData icon;

  const OnboardingStep({
    required this.title,
    required this.description,
    required this.icon,
  });
}
