import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/ewumate_app_bar.dart';
import '../../../core/widgets/glass_kit.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/primitives/ewu_search_field.dart';
import '../../../core/widgets/primitives/ewu_stats.dart';
import '../../onboarding/onboarding_routes.dart';
import '../data/tutorial_model.dart';
import '../data/tutorials_repository.dart';

final tutorialsProvider = FutureProvider<List<Tutorial>>((ref) => ref.read(tutorialsRepositoryProvider).fetchAll());

/// Questions students ask, answered from how the app really works.
const quickAnswers = <String, String>{
  'Why is a class missing?':
      'Classes come from the sections you are in. Run Portal Sync, or add the course in the Course Browser. '
          'On holidays and in the semester break there are no classes to show. '
          'For an extra class on one day, use the plus in Manage Schedule.',
  'How is my CGPA worked out?':
      'Grade point times credits for every course, added up and divided by the credits. '
          'If you took a course again, only your best grade counts. W and I do not count. '
          'Each semester uses the grading scale the university had at that time.',
  'Is my portal password safe?':
      'Portal Sync uses it once to read your courses. It is not saved in the browser. '
          'If you ask us to register for you in Advising, we also keep it encrypted on our server.',
  'How do reminders work?':
      'Before your first class of the day we remind you 60, 30 and 15 minutes ahead. '
          'Between classes it is 30 and 15 minutes, or 5 when there is no real break. '
          'You can add your own times in Class reminders.',
  'My teacher is not announced. What can I do?':
      'If you know who teaches the section, send it in Faculty Assignment with a screenshot. '
          'We check it, and then everyone in the section sees it.',
};

class TutorialsScreen extends ConsumerStatefulWidget {
  const TutorialsScreen({super.key});

  @override
  ConsumerState<TutorialsScreen> createState() => _TutorialsScreenState();
}

class _TutorialsScreenState extends ConsumerState<TutorialsScreen> {
  final _search = TextEditingController();
  final _open = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _play(Tutorial t) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(t.youtubeUrl), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the video.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final q = _search.text.trim().toLowerCase();
    bool hit(String s) => q.isEmpty || s.toLowerCase().contains(q);
    final all = [...ref.watch(tutorialsProvider).value ?? const <Tutorial>[]]
      ..sort((a, b) => a.isFeatured == b.isFeatured ? a.displayOrder.compareTo(b.displayOrder) : (a.isFeatured ? -1 : 1));
    final videos = [for (final t in all) if (hit('${t.title} ${t.description ?? ''} ${t.category}')) t];
    final answers = [for (final e in quickAnswers.entries) if (hit('${e.key} ${e.value}')) e];

    return FullGradientScaffold(
      appBar: const EWUmateAppBar(title: 'Help and tutorials', showBack: true),
      body: EwuRefresh(
        onRefresh: () async => ref.invalidate(tutorialsProvider),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.xl),
          children: [
            EwuSearchField(controller: _search, hint: 'What do you need help with?', onChanged: (_) => setState(() {})),
            if (videos.isEmpty && answers.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: EwuEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Nothing found',
                  subtitle: 'Try other words, or write to us from your profile.',
                ),
              ),
            if (videos.isNotEmpty) ...[
              const EwuHeading('Start here'),
              EwuGroup(children: [for (final t in videos) _VideoRow(t, onTap: () => _play(t))]),
            ],
            if (answers.isNotEmpty) ...[
              const EwuHeading('Quick answers'),
              EwuGroup(
                children: [
                  for (final e in answers)
                    () {
                      final open = _open.contains(e.key);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          EwuRow(
                            title: e.key,
                            onTap: () => setState(() => open ? _open.remove(e.key) : _open.add(e.key)),
                            trailing: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                                color: c.textMuted, semanticLabel: open ? 'Close' : 'Open'),
                          ),
                          if (open)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              child: Text(e.value, style: EwuText.body(c.textSecondary)),
                            ),
                        ],
                      );
                    }(),
                ],
              ),
            ],
            const SizedBox(height: EwuSpace.lg),
            EwuPillButton(
              label: 'Show the tour again',
              icon: Icons.replay_rounded,
              height: 52,
              variant: EwuButtonVariant.secondary,
              onPressed: () => context.push(OnboardingRoutes.tour),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoRow extends StatelessWidget {
  final Tutorial video;
  final VoidCallback onTap;
  const _VideoRow(this.video, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final about = (video.description ?? '').trim().split('\n').first.trim();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(EwuRadius.control),
              child: SizedBox(
                width: 104,
                height: 62,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: c.accentTint),
                    if (video.resolvedThumbnail.isNotEmpty)
                      Image.network(video.resolvedThumbnail,
                          fit: BoxFit.cover, cacheWidth: 320, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                        child: Icon(Icons.play_circle_rounded, size: 30, color: c.accent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: EwuSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(video.title, style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                  if (about.isNotEmpty)
                    Text(about,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
