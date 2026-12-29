import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_chips.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_search_field.dart';
import 'faculty_list_screen.dart';
import 'providers/faculty_providers.dart';
import 'widgets/faculty_card.dart';

class FacultyDirectoryScreen extends ConsumerStatefulWidget {
  const FacultyDirectoryScreen({super.key});

  @override
  ConsumerState<FacultyDirectoryScreen> createState() => _FacultyDirectoryScreenState();
}

class _FacultyDirectoryScreenState extends ConsumerState<FacultyDirectoryScreen> {
  late final _search = TextEditingController(text: ref.read(facultySearchQueryProvider));
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: text.isEmpty ? 0 : 250), () {
      if (mounted) ref.read(facultySearchQueryProvider.notifier).state = text;
    });
  }

  void _showEveryone() {
    _debounce?.cancel();
    _search.clear();
    ref.read(facultySearchQueryProvider.notifier).state = '';
    ref.read(facultyDepartmentFilterProvider.notifier).state = 'All';
  }

  @override
  Widget build(BuildContext context) {
    final departments = facultyDepartments(ref.watch(allFacultyProvider).value ?? const []);
    final department = ref.watch(facultyDepartmentFilterProvider);
    final ratings = ref.watch(facultyRatingsProvider).value ?? const {};

    return FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: 'Faculty Directory',
        showBack: true,
        actions: [
          IconButton(
            tooltip: 'Faculty list',
            icon: Icon(Icons.description_outlined, color: context.ewuColors.textPrimary),
            onPressed: () => context.push(FacultyListScreen.path),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.sm),
            child: EwuSearchField(controller: _search, hint: 'Name, initials or email', onChanged: _onSearch),
          ),
          EwuChips<String>(
            items: {for (final d in departments) d: d},
            selected: department,
            onSelected: (d) => ref.read(facultyDepartmentFilterProvider.notifier).state = d,
          ),
          const SizedBox(height: EwuSpace.sm),
          Expanded(
            child: EwuRefresh(
              onRefresh: () async {
                ref.invalidate(allFacultyProvider);
                ref.invalidate(facultyRatingsProvider);
              },
              child: ref.watch(facultyDirectoryProvider).when(
                    skipLoadingOnReload: true,
                    loading: () => const EwuLoading(),
                    error: (e, _) => _message(
                      EwuEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load the directory',
                        subtitle: AuthErrorUtils.getFriendlyMessage(e),
                        actionLabel: 'Try again',
                        onAction: () => ref.invalidate(allFacultyProvider),
                      ),
                    ),
                    data: (list) => list.isEmpty
                        ? _message(
                            EwuEmptyState(
                              icon: Icons.person_search_rounded,
                              title: 'No one found',
                              subtitle: department == 'All'
                                  ? 'Try part of the name, or the initials.'
                                  : 'No match in $department. Try all departments.',
                              actionLabel: 'Show everyone',
                              onAction: _showEveryone,
                            ),
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.xl),
                            itemCount: list.length,
                            itemBuilder: (context, i) => FacultyCard(
                              faculty: list[i],
                              rating: ratings[list[i].shortName.trim().toUpperCase()],
                              onTap: () => context.push('/services/faculty-directory/details', extra: list[i]),
                            ),
                          ),
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(Widget child) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 60, EwuSpace.lg, EwuSpace.xl),
        children: [child],
      );
}
