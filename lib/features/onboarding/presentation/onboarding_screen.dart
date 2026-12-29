import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/tutorial_service.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/screen_lock_gate.dart';
import '../course_history_screen.dart';
import '../onboarding_routes.dart';
import '../program_selection_screen.dart';
import 'profile_setup_screen.dart';
import 'welcome_tour_screen.dart';

export '../onboarding_routes.dart';

/// First-run onboarding as one stepper: profile, program, course history and
/// the welcome tour last. Opened on a later step (the course history to edit
/// grades, or the tour on its own) it shows that step alone.
class OnboardingScreen extends ConsumerStatefulWidget {
  final OnboardingStepId initialStep;
  final String? admittedSemester;

  /// The course history alone, to edit it after onboarding.
  final bool editCourses;

  /// Builds a step's content; tests replace the real screens.
  @visibleForTesting
  final Widget Function(OnboardingStepId step, OnboardingFlow flow)? stepBuilder;

  const OnboardingScreen({
    super.key,
    this.initialStep = OnboardingStepId.profile,
    this.admittedSemester,
    this.editCourses = false,
    this.stepBuilder,
  });

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

/// What a step calls when it is done.
class OnboardingFlow {
  final void Function({String? admittedSemester}) next;

  /// The semester picked on the program step, for the course history.
  final String? admittedSemester;
  const OnboardingFlow({required this.next, this.admittedSemester});
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late OnboardingStepId _step = widget.initialStep;
  late String? _admitted = widget.admittedSemester;

  /// The tour opened on its own (or the course history to edit) has no stepper.
  bool get _alone => widget.editCourses || widget.initialStep == OnboardingStepId.tour;

  @override
  void didUpdateWidget(covariant OnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStep != widget.initialStep) _step = widget.initialStep;
    if (widget.admittedSemester != null) _admitted = widget.admittedSemester;
  }

  Future<void> _next({String? admittedSemester}) async {
    if (admittedSemester != null) _admitted = admittedSemester;
    switch (_step) {
      case OnboardingStepId.profile:
        setState(() => _step = OnboardingStepId.program);
      case OnboardingStepId.program:
        setState(() => _step = OnboardingStepId.courses);
      case OnboardingStepId.courses:
        // Onboarding is complete; the tour is the last step unless it was
        // seen or an admin locked it (a locked step could never finish).
        final seen = await TutorialService().hasCompletedWelcomeTour();
        if (!mounted) return;
        if (seen || _isLocked(OnboardingStepId.tour)) {
          context.go('/dashboard');
        } else {
          setState(() => _step = OnboardingStepId.tour);
        }
      case OnboardingStepId.tour:
        context.go('/dashboard');
    }
  }

  bool _isLocked(OnboardingStepId step) => ref.read(screenLockMessageProvider(step.lockPath)) != null;

  /// Each step keeps the admin lock of the screen it replaced.
  Widget _content(OnboardingStepId step) =>
      ScreenLockGate(lockPath: step.lockPath, child: _stepScreen(step));

  Widget _stepScreen(OnboardingStepId step) {
    final flow = OnboardingFlow(next: _next, admittedSemester: _admitted);
    final custom = widget.stepBuilder;
    if (custom != null) return custom(step, flow);
    final embedded = !_alone;
    return switch (step) {
      OnboardingStepId.profile => ProfileSetupScreen(embedded: embedded, onDone: () => flow.next()),
      OnboardingStepId.program =>
        ProgramSelectionScreen(embedded: embedded, onDone: (sem) => flow.next(admittedSemester: sem)),
      OnboardingStepId.courses => CourseHistoryScreen(
          embedded: embedded,
          isEditMode: widget.editCourses,
          admittedSemester: _admitted,
          onDone: () => flow.next(),
        ),
      OnboardingStepId.tour => WelcomeTourScreen(onDone: () => flow.next()),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_alone) return KeyedSubtree(key: ValueKey(_step), child: _content(_step));

    // The tour has its own pages and its own way out.
    if (_step == OnboardingStepId.tour) return KeyedSubtree(key: ValueKey(_step), child: _content(_step));

    final back = switch (_step) {
      OnboardingStepId.program => OnboardingStepId.profile,
      OnboardingStepId.courses => OnboardingStepId.program,
      _ => null,
    };
    void goBack() => setState(() => _step = back!);
    final c = context.ewuColors;
    return EwuBack(
      onBack: back == null ? null : goBack,
      child: FullGradientScaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: back == null
              ? null
              : IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: goBack),
          title: const Text('Set up'),
          actions: [
            Center(child: Text('${_step.index + 1} of 3', style: EwuText.label(c.textSecondary))),
            const SizedBox(width: EwuSpace.xl),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.sm),
              child: EwuSteps(step: _step.index + 1, of: 3),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: KeyedSubtree(key: ValueKey(_step), child: _content(_step)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
