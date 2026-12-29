import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/onboarding_steps.dart';
import '../../../core/models/course_metadata.dart';
import '../../../core/services/screen_protection_service.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_picker.dart';
import '../../../core/widgets/primitives/ewu_search_field.dart';
import 'providers/course_browser_providers.dart';
import 'widgets/course_card.dart';

class CourseBrowserScreen extends ConsumerStatefulWidget {
  const CourseBrowserScreen({super.key});

  @override
  ConsumerState<CourseBrowserScreen> createState() => _CourseBrowserScreenState();
}

class _CourseBrowserScreenState extends ConsumerState<CourseBrowserScreen> {
  late final _search = TextEditingController(text: ref.read(courseSearchQueryProvider));
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(selectedSemesterScopeProvider) == SemesterScope.upcoming) ScreenProtectionService.enableProtection();
      OnboardingOverlay.show(
        context: context,
        featureKey: OnboardingSteps.courseBrowserKey,
        steps: OnboardingSteps.courseBrowser,
      );
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    ScreenProtectionService.disableProtection();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: text.isEmpty ? 0 : 250), () {
      if (mounted) ref.read(courseSearchQueryProvider.notifier).state = text;
    });
  }

  /// Next semester's sections may not be photographed.
  void _setScope(SemesterScope scope) {
    scope == SemesterScope.upcoming
        ? ScreenProtectionService.enableProtection()
        : ScreenProtectionService.disableProtection();
    ref.read(selectedSemesterScopeProvider.notifier).state = scope;
  }

  Future<void> _filter() async {
    final now = ref.read(courseBrowserFilterProvider);
    final credits = await showEwuPicker<String>(
      context,
      title: 'Credits',
      selected: now ?? '',
      options: const [
        EwuOption('', 'Any'),
        EwuOption('1.0', '1 credit'),
        EwuOption('1.5', '1.5 credits'),
        EwuOption('3.0', '3 credits'),
        EwuOption('4.0', '4 credits'),
      ],
    );
    if (credits != null && mounted) {
      ref.read(courseBrowserFilterProvider.notifier).state = credits.isEmpty ? null : credits;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final scope = ref.watch(selectedSemesterScopeProvider);
    final upcoming = scope == SemesterScope.upcoming;
    final taken = ref.watch(courseBrowserTabProvider) == 'taken';
    final semester = ref.watch(selectedBrowserSemesterCodeProvider).value ?? '';
    final credits = ref.watch(courseBrowserFilterProvider);
    final courses = ref.watch(taken ? takenCoursesProvider : availableCoursesProvider);

    return FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: 'Course Browser',
        showBack: true,
        // Opened from a link there is no page to go back to.
        onBack: () => context.canPop() ? context.pop() : context.go('/dashboard'),
        actions: [
          IconButton(
            tooltip: credits == null ? 'Filter by credits' : 'Filter: $credits credits',
            icon: Icon(Icons.tune_rounded, color: credits == null ? c.textPrimary : c.accent),
            onPressed: _filter,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.sm),
            child: Column(
              children: [
                EwuSearchField(controller: _search, hint: 'Course code, for example CSE101', onChanged: _onSearch),
                const SizedBox(height: EwuSpace.sm),
                _bar(EwuSegments<SemesterScope>(
                  items: const {SemesterScope.active: 'Active term', SemesterScope.upcoming: 'Upcoming term'},
                  selected: scope,
                  onSelected: _setScope,
                )),
                const SizedBox(height: EwuSpace.sm),
                _bar(EwuSegments<bool>(
                  items: {false: 'Available', true: upcoming ? 'Planned' : 'Taken'},
                  selected: taken,
                  onSelected: (v) => ref.read(courseBrowserTabProvider.notifier).state = v ? 'taken' : 'available',
                )),
              ],
            ),
          ),
          Expanded(
            child: EwuRefresh(
              onRefresh: () async {
                ref.invalidate(browserAvailableCoursesProvider);
                ref.invalidate(userEnrollmentsProvider);
                ref.invalidate(userEnrollmentDetailsProvider);
              },
              child: courses.when(
                skipLoadingOnReload: true,
                loading: () => const EwuLoading(),
                error: (e, _) => _message(EwuEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load the courses',
                  subtitle: AuthErrorUtils.getFriendlyMessage(e),
                )),
                data: (list) => list.isEmpty ? _message(_empty(taken, upcoming, semester)) : _list(list),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(Widget child) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: context.ewuColors.surface, borderRadius: BorderRadius.circular(EwuRadius.control + 4)),
        child: child,
      );

  Widget _list(List<CourseMetadata> list) => ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xl),
        itemCount: list.length,
        itemBuilder: (_, i) => CourseCard(key: ValueKey(list[i].code), course: list[i]),
      );

  Widget _empty(bool taken, bool upcoming, String semester) {
    final name = semester.isEmpty ? 'this term' : semesterLabel(semester);
    if (ref.read(courseSearchQueryProvider).trim().isNotEmpty || (!taken && ref.read(courseBrowserFilterProvider) != null)) {
      return const EwuEmptyState(
          icon: Icons.search_off_rounded, title: 'No courses found', subtitle: 'Try fewer letters, or no filter.');
    }
    if (!taken) {
      return EwuEmptyState(
          icon: Icons.menu_book_outlined, title: 'No sections yet', subtitle: 'The university has not published $name yet.');
    }
    return EwuEmptyState(
      icon: upcoming ? Icons.bookmark_border_rounded : Icons.school_outlined,
      title: upcoming ? 'Nothing planned yet' : 'No courses in $name',
      subtitle: 'Find a course in Available and tap the plus.',
      actionLabel: 'See available courses',
      onAction: () => ref.read(courseBrowserTabProvider.notifier).state = 'available',
    );
  }

  Widget _message(Widget child) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 40, EwuSpace.lg, EwuSpace.xl),
        children: [child],
      );
}
