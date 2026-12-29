import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_course_code.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_search_field.dart';
import '../../../core/widgets/primitives/ewu_upload.dart';
import '../data/material_kinds.dart';
import '../data/models/study_material.dart';
import '../data/repositories/study_vault_repository.dart';
import 'providers/study_vault_providers.dart';
import 'study_vault_screen.dart' show openMaterial;

/// The files this student shared, and where each one stands.
class MyStudyMaterialsScreen extends ConsumerStatefulWidget {
  const MyStudyMaterialsScreen({super.key});

  @override
  ConsumerState<MyStudyMaterialsScreen> createState() => _MyStudyMaterialsScreenState();
}

class _MyStudyMaterialsScreenState extends ConsumerState<MyStudyMaterialsScreen> {
  final _search = TextEditingController();
  String? _removing;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _remove(StudyMaterial item) async {
    // A file nobody has seen yet goes at once; for a shared one we are asked first.
    final waiting = item.status == 'pending';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this file?'),
        content: Text('${item.fileName}\n\n'
            '${waiting ? 'You cannot undo this.' : 'Other students use it, so we look at your request first.'}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(waiting ? 'Remove' : 'Ask to remove', style: EwuText.label(context.ewuColors.error)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _removing = item.id);
    String said;
    try {
      await ref.read(studyVaultRepositoryProvider).deleteOrRequestRemoval(item);
      said = waiting ? 'File removed' : 'Request sent';
    } catch (e) {
      said = AuthErrorUtils.getFriendlyMessage(e);
    }
    if (!mounted) return;
    setState(() => _removing = null);
    ref.invalidate(myStudyMaterialsProvider);
    ref.invalidate(mySharedCountProvider);
    ref.invalidate(studyMaterialsProvider);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(said)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'My files', showBack: true),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: EwuRefresh(
                onRefresh: () async {
                  ref.invalidate(myStudyMaterialsProvider);
                  ref.invalidate(mySharedCountProvider);
                },
                child: ref.watch(myStudyMaterialsProvider).when(
                      loading: () => const EwuLoading(),
                      error: (e, _) => _list([
                        EwuEmptyState(
                          icon: Icons.cloud_off_rounded,
                          title: 'Could not load your files',
                          subtitle: AuthErrorUtils.getFriendlyMessage(e),
                          actionLabel: 'Try again',
                          onAction: () => ref.invalidate(myStudyMaterialsProvider),
                        ),
                      ]),
                      data: (all) {
                        if (all.isEmpty) {
                          return _list(const [
                            SizedBox(height: 40),
                            EwuEmptyState(
                              icon: Icons.folder_open_rounded,
                              title: 'No files yet',
                              subtitle: 'Share your notes or old questions and help the next student.',
                            ),
                          ]);
                        }
                        final q = _search.text.trim().toLowerCase();
                        final shown = [
                          for (final m in all)
                            if (q.isEmpty ||
                                [m.fileName, m.courseCode, m.facultyInitial, m.fileType]
                                    .any((s) => (s ?? '').toLowerCase().contains(q)))
                              m,
                        ];
                        final listed = all.where((m) => m.status == 'approved').length;
                        // The list stops at 100, so the total comes from the server.
                        final total = ref.watch(mySharedCountProvider).value ?? listed;
                        final shared = total > listed ? total : listed;
                        return _list([
                          Text('$shared ${shared == 1 ? 'file' : 'files'} shared', style: EwuText.display(c.textPrimary)),
                          const SizedBox(height: EwuSpace.xxs),
                          Text(
                            shared == 0 ? 'We check each file before others see it.' : 'Thank you for helping other students.',
                            style: EwuText.body(c.textSecondary),
                          ),
                          const SizedBox(height: EwuSpace.md),
                          if (shared > listed) ...[
                            Text('Your newest ${all.length} are below.',
                                style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                            const SizedBox(height: EwuSpace.sm),
                          ],
                          if (all.length > 8) ...[
                            EwuSearchField(
                                controller: _search, hint: 'Course, faculty or title', onChanged: (_) => setState(() {})),
                            const SizedBox(height: EwuSpace.sm),
                          ],
                          if (shown.isEmpty)
                            const EwuEmptyState(
                                icon: Icons.search_off_rounded, title: 'Nothing found', subtitle: 'Try fewer letters.')
                          else
                            EwuGroup(children: [
                              for (final m in shown)
                                MyFileRow(
                                  m,
                                  busy: _removing == m.id,
                                  onOpen: () => openMaterial(context, m),
                                  onRemove: m.status == 'removal_requested' ? null : () => _remove(m),
                                ),
                            ]),
                        ]);
                      },
                    ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.md),
              child: SizedBox(
                width: double.infinity,
                child: EwuPillButton(
                  label: 'Share a file',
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

  Widget _list(List<Widget> children) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xl),
        children: children,
      );
}

class MyFileRow extends StatelessWidget {
  final StudyMaterial item;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;
  const MyFileRow(this.item, {super.key, required this.onOpen, required this.onRemove, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final (state, color) = switch (item.status) {
      'approved' => (null, c.success),
      'rejected' => ('Not accepted', c.error),
      'removal_requested' => ('Being removed', c.textSecondary),
      _ => ('In review, usually within a day', c.warning),
    };
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            EwuCourseCode(item.courseCode ?? ''),
            const SizedBox(width: EwuSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                  Text('${materialKindName(item.fileType)}, ${fileSize(item.fileSizeBytes)}',
                      style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  if (state != null) Text(state, style: EwuText.label(color, weight: FontWeight.w500)),
                ],
              ),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              PopupMenuButton<VoidCallback>(
                tooltip: 'More for ${item.fileName}',
                icon: Icon(Icons.more_vert_rounded, color: c.textSecondary, size: 20),
                onSelected: (run) => run(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: onOpen, child: const Text('Open')),
                  if (onRemove != null) PopupMenuItem(value: onRemove, child: const Text('Remove')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
