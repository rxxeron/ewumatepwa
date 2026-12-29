/// The steps of first-run onboarding, in order.
enum OnboardingStepId {
  profile('Profile', '/onboarding/profile-setup'),
  program('Program', '/onboarding/program'),
  courses('Courses', '/onboarding/course-history'),
  tour('Tour', '/onboarding/welcome-tour');

  final String label;

  /// The path this step had as its own screen; its admin lock key.
  final String lockPath;
  const OnboardingStepId(this.label, this.lockPath);

  static OnboardingStepId parse(String? name) =>
      OnboardingStepId.values.firstWhere((s) => s.name == name, orElse: () => OnboardingStepId.profile);
}

/// Paths of the onboarding stepper. Old paths redirect here (see app_router).
abstract final class OnboardingRoutes {
  static const root = '/onboarding';

  /// [step] of the stepper. [admitted] preselects the semester of the course
  /// history; [edit] opens the course history alone to edit it later.
  static String step(OnboardingStepId step, {String? admitted, bool edit = false}) => Uri(
        path: root,
        queryParameters: {
          'step': step.name,
          if (admitted != null && admitted.isNotEmpty) 'admitted': admitted,
          if (edit) 'edit': '1',
        },
      ).toString();

  /// The course history on its own, to correct grades after onboarding.
  static final editCourses = step(OnboardingStepId.courses, edit: true);

  /// The welcome tour on its own (first launch after onboarding, or a replay).
  static final tour = step(OnboardingStepId.tour);
}
