import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/academic_providers.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_stats.dart';
import '../../../core/widgets/primitives/ewu_surface_card.dart';

typedef FacultyListVersion = ({String semester, DateTime? time, String url});

const _folder = 'https://drive.google.com/drive/folders/117C1TyXx4Q1q1ihcgJoE1xk7CzCYniSD';

/// Newest first, the last one of each day, at most the last seven days.
List<FacultyListVersion> facultyListVersions(List<Map<String, dynamic>> snapshots) {
  final all = <FacultyListVersion>[
    for (final s in snapshots)
      (
        semester: semesterLabel('${s['semester'] ?? ''}'),
        time: DateTime.tryParse('${s['timestamp'] ?? ''}')?.toLocal(),
        url: '${s['drive_link'] ?? s['drive_folder_url'] ?? s['url'] ?? _folder}',
      ),
  ]..sort((a, b) => (b.time ?? DateTime(0)).compareTo(a.time ?? DateTime(0)));
  final days = <String>{};
  return [
    for (final v in all)
      if (days.length < 7 && days.add(v.time == null ? v.url : DateFormat('yyyyMMdd').format(v.time!))) v,
  ];
}

/// The university's list of who teaches what, and its earlier versions. Each
/// opens in the app's own protected reader.
class FacultyListScreen extends ConsumerWidget {
  const FacultyListScreen({super.key});

  static const path = '/services/faculty-list';

  static String _day(DateTime d) => DateFormat(d.year == DateTime.now().year ? 'd MMMM' : 'd MMM yyyy').format(d);

  static String _when(DateTime d) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    return '${days == 0 ? 'today' : days == 1 ? 'yesterday' : _day(d)} at ${DateFormat('h:mm a').format(d)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ewuColors;
    // Google Drive does not let a website read the file, so it opens in its own tab.
    void open(FacultyListVersion v) => launchUrl(Uri.parse(v.url), mode: LaunchMode.externalApplication);

    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'Faculty List', showBack: true),
      body: EwuRefresh(
        onRefresh: () => ref.refresh(facultySnapshotsProvider.future),
        child: ref.watch(facultySnapshotsProvider).when(
              loading: () => const EwuLoading(),
              error: (e, _) => _list([
                EwuEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load the list',
                  subtitle: AuthErrorUtils.getFriendlyMessage(e),
                  actionLabel: 'Try again',
                  onAction: () => ref.invalidate(facultySnapshotsProvider),
                ),
              ]),
              data: (snapshots) {
                final versions = facultyListVersions(snapshots);
                final latest = versions.firstOrNull ?? (semester: '', time: null, url: _folder);
                final older = versions.skip(1).toList();
                return _list([
                  EwuSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(latest.semester.isEmpty ? 'Class schedule' : '${latest.semester} schedule',
                            style: EwuText.headline(c.textPrimary)),
                        const SizedBox(height: EwuSpace.xxs),
                        Text(
                          latest.time == null ? 'Opens in a new tab.' : 'Updated ${_when(latest.time!)}. Opens in a new tab.',
                          style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                        ),
                        const SizedBox(height: EwuSpace.sm),
                        EwuPillButton(label: 'Open the latest', height: 48, onPressed: () => open(latest)),
                      ],
                    ),
                  ),
                  if (older.isNotEmpty) const EwuHeading('Earlier versions'),
                  for (final v in older)
                    EwuGroup(
                      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
                      children: [
                        EwuRow(
                          icon: Icons.description_outlined,
                          title: v.time == null ? 'Earlier list' : _day(v.time!),
                          subtitle: [v.semester, if (v.time != null) DateFormat('h:mm a').format(v.time!)]
                              .where((s) => s.isNotEmpty)
                              .join(', '),
                          onTap: () => open(v),
                          trailing: EwuRow.chevron(context),
                        ),
                      ],
                    ),
                ]);
              },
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
