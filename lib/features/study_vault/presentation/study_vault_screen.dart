import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/onboarding_steps.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/onboarding_overlay.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_picker.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_search_field.dart';
import '../../../core/widgets/primitives/ewu_upload.dart';
import '../data/material_kinds.dart';
import '../data/models/study_material.dart';
import 'providers/study_vault_providers.dart';
import 'widgets/material_pickers.dart';

/// Opens a shared file; says so when that fails.
Future<void> openMaterial(BuildContext context, StudyMaterial item) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse('https://drive.google.com/file/d/${item.driveFileId}/view?usp=drivesdk'));
  } catch (_) {}
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the file.')));
  }
}

class StudyVaultScreen extends ConsumerStatefulWidget {
  const StudyVaultScreen({super.key});

  @override
  ConsumerState<StudyVaultScreen> createState() => _StudyVaultScreenState();
}

class _StudyVaultScreenState extends ConsumerState<StudyVaultScreen> {
  late final _search = TextEditingController(text: ref.read(vaultFiltersProvider)['searchQuery'] ?? '');
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        OnboardingOverlay.show(
          context: context,
          featureKey: OnboardingSteps.studyVaultKey,
          steps: OnboardingSteps.studyVault,
        );
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _set(String filter, String? value) {
    final now = ref.read(vaultFiltersProvider);
    if (now[filter] != value) ref.read(vaultFiltersProvider.notifier).state = {...now, filter: value};
  }

  /// Every search is a trip to the server, so it waits for a pause and for
  /// three letters (or CE and CS).
  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(Duration(milliseconds: text.isEmpty ? 0 : 400), () {
      final q = text.trim();
      final enough = q.length > 2 || const ['CE', 'CS'].contains(q.toUpperCase());
      if (mounted) _set('searchQuery', enough ? q : null);
    });
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    ref.read(vaultFiltersProvider.notifier).state = {};
  }

  Future<void> _pick(String filter) async {
    final value = switch (filter) {
      'facultyInitial' => await pickTeacher(context, ref),
      'courseCode' => await pickCourse(context, ref),
      'semester' => await _pickSemester(),
      _ => await showEwuPicker<String>(
          context,
          title: 'Type',
          options: [for (final k in materialKinds.keys) EwuOption(k, k)],
        ),
    };
    if (value != null && mounted) _set(filter, value);
  }

  Future<String?> _pickSemester() async {
    final semesters = await ref.read(semestersProvider.future);
    if (!mounted) return null;
    return showEwuPicker<String>(
      context,
      title: 'Semester',
      options: [for (final s in semesters) EwuOption(s['value']!, s['label']!)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final filters = ref.watch(vaultFiltersProvider);
    final filtered = filters.values.any((v) => v != null);

    return FullGradientScaffold(
      appBar: EWUmateAppBar(
        title: 'Study Materials',
        showBack: true,
        actions: [
          IconButton(
            icon: Icon(Icons.folder_shared_outlined, color: c.textPrimary),
            tooltip: 'My files',
            onPressed: () => context.push('/services/study-vault/my-uploads'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.sm),
              child: EwuSearchField(controller: _search, hint: 'Course, faculty or title', onChanged: _onSearch),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: EwuSpace.lg),
              child: Row(
                children: [
                  for (final (key, name) in const [
                    ('facultyInitial', 'Faculty'),
                    ('courseCode', 'Course'),
                    ('semester', 'Semester'),
                    ('fileType', 'Type'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: EwuSpace.xs),
                      child: _FilterChip(
                        name: name,
                        value: key == 'semester' && filters[key] != null ? semesterLabel(filters[key]!) : filters[key],
                        onTap: () => filters[key] == null ? _pick(key) : _set(key, null),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: EwuSpace.sm),
            Expanded(
              child: EwuRefresh(
                onRefresh: () async => ref.invalidate(studyMaterialsProvider),
                child: ref.watch(studyMaterialsProvider).when(
                      loading: () => const EwuLoading(),
                      error: (e, _) => _message(EwuEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load the files',
                        subtitle: AuthErrorUtils.getFriendlyMessage(e),
                        actionLabel: 'Try again',
                        onAction: () => ref.invalidate(studyMaterialsProvider),
                      )),
                      data: (items) => items.isEmpty
                          ? _message(EwuEmptyState(
                              icon: Icons.folder_open_rounded,
                              title: 'No files found',
                              subtitle: filtered ? 'Try fewer filters.' : 'Yours can be the first.',
                              actionLabel: filtered ? 'Clear filters' : null,
                              onAction: filtered ? _clear : null,
                            ))
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.md),
                              itemCount: items.length,
                              itemBuilder: (context, i) => MaterialRow(items[i]),
                            ),
                    ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
              child: SizedBox(
                width: double.infinity,
                child: EwuPillButton(
                  label: 'Upload Material',
                  height: 52,
                  onPressed: () => context.push('/services/study-vault/upload'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(Widget child) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 40, EwuSpace.lg, EwuSpace.xl),
        children: [child],
      );
}

/// One shared file. A tap opens it.
class MaterialRow extends StatelessWidget {
  final StudyMaterial item;
  const MaterialRow(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return EwuGroup(
      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
      children: [
        EwuRow(
          icon: fileIcon(item.fileName),
          iconColor: c.accent,
          title: item.fileName,
          subtitle: [item.courseCode ?? '', item.facultyInitial ?? '', materialKindName(item.fileType)]
              .where((s) => s.isNotEmpty)
              .join(', '),
          onTap: () => openMaterial(context, item),
          trailing: Icon(Icons.download_rounded, color: c.textSecondary, semanticLabel: 'Open'),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String name;
  final String? value;
  final VoidCallback onTap;
  const _FilterChip({required this.name, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final on = value != null;
    final color = on ? c.onAccent : c.textSecondary;
    return Semantics(
      button: true,
      label: on ? '$name: $value. Clear' : name,
      excludeSemantics: true,
      child: Material(
        color: on ? c.accent : c.surface,
        borderRadius: BorderRadius.circular(EwuRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Text(value ?? name, style: EwuText.label(color, weight: FontWeight.w500)),
                const SizedBox(width: 4),
                Icon(on ? Icons.close_rounded : Icons.expand_more_rounded, size: 18, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
