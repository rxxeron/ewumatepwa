import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/utils/error_utils.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/ewu_campus.dart';
import '../../../core/widgets/primitives/ewu_chips.dart';
import '../../../core/widgets/primitives/ewu_empty_state.dart';
import '../../../core/widgets/primitives/ewu_group.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/widgets/screen_lock_gate.dart';
import '../data/feedback_repository.dart';

/// Opens the sheet to report something, or the messages sent before with their
/// replies. Keeps the admin lock the /feedback screen had.
Future<void> showFeedbackSheet(BuildContext context, {bool openHistory = false}) => showAppSheet<void>(
      context,
      builder: (_) => ScreenLockGate(lockPath: '/feedback', child: FeedbackSheet(openHistory: openHistory)),
    );

final myFeedbackProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(feedbackRepositoryProvider).myFeedbacks());

final appVersionProvider = FutureProvider<String>((ref) async {
  final v = await PackageInfo.fromPlatform();
  return '${v.version} (${v.buildNumber})';
});

class FeedbackSheet extends ConsumerStatefulWidget {
  final bool openHistory;
  const FeedbackSheet({super.key, this.openHistory = false});

  @override
  ConsumerState<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends ConsumerState<FeedbackSheet> {
  late bool _history = widget.openHistory;
  final _message = TextEditingController();
  final _reply = TextEditingController();
  bool _idea = false;
  bool _busy = false;
  String? _problem;

  /// The message whose replies are open.
  String? _open;

  @override
  void dispose() {
    _message.dispose();
    _reply.dispose();
    super.dispose();
  }

  /// Runs [send]; true when it worked.
  Future<bool> _try(Future<void> Function() send) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await send();
      return true;
    } catch (e) {
      if (mounted) setState(() => _problem = AuthErrorUtils.getFriendlyMessage(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty) return setState(() => _problem = 'Write a few words first.');
    // The developer sees only the text, so an idea says that it is one.
    final sent = await _try(() => ref.read(feedbackRepositoryProvider).send(_idea ? 'Idea: $text' : text));
    if (!sent || !mounted) return;
    _message.clear();
    ref.invalidate(myFeedbackProvider);
    setState(() => _history = true);
  }

  Future<void> _answer(String id) async {
    final text = _reply.text.trim();
    if (text.isEmpty || _busy) return;
    if (await _try(() => ref.read(feedbackRepositoryProvider).reply(id, text)) && mounted) {
      _reply.clear();
      ref.invalidate(myFeedbackProvider);
    }
  }

  Future<void> _link(String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) setState(() => _problem = 'Could not open that app.');
  }

  @override
  Widget build(BuildContext context) => _history ? _messages(context) : _form(context);

  Widget _problemLine(EwuColors c) => Padding(
        padding: const EdgeInsets.only(top: EwuSpace.xs),
        child: Semantics(liveRegion: true, child: Text(_problem!, style: EwuText.label(c.error, weight: FontWeight.w500))),
      );

  Widget _form(BuildContext context) {
    final c = context.ewuColors;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.lg, EwuSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Report an issue or idea', style: EwuText.title(c.textPrimary)),
          const SizedBox(height: EwuSpace.sm),
          EwuChips<bool>(
            padding: EdgeInsets.zero,
            items: const {false: 'Something is wrong', true: 'An idea'},
            selected: _idea,
            onSelected: (v) => setState(() => _idea = v),
          ),
          const SizedBox(height: EwuSpace.sm),
          Semantics(
            label: 'Your message',
            child: TextField(
              controller: _message,
              minLines: 4,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              style: EwuText.body(c.textPrimary),
              decoration: InputDecoration(
                hintText: _idea ? 'What would make the app better?' : 'What happened, and on which page?',
              ),
            ),
          ),
          if (_problem != null) _problemLine(c),
          const SizedBox(height: EwuSpace.md),
          EwuPillButton(label: 'Send', height: 52, isLoading: _busy, onPressed: _busy ? null : _send),
          const SizedBox(height: EwuSpace.xs),
          TextButton(
            onPressed: () => setState(() {
              _history = true;
              _problem = null;
            }),
            child: const Text('My messages and replies'),
          ),
          Divider(height: EwuSpace.lg, color: c.borderSubtle),
          Text('Or write to the developer', style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
          Wrap(
            children: [
              for (final (name, url) in const [
                ('WhatsApp', 'https://wa.me/880601487027'),
                ('Facebook', 'https://www.facebook.com/rakibulhasanrakib.90.12'),
                ('Email', 'mailto:rhrakibulhasan279@gmail.com'),
              ])
                TextButton(
                  onPressed: () => _link(url),
                  style: TextButton.styleFrom(padding: const EdgeInsets.only(right: EwuSpace.lg), minimumSize: const Size(48, 48)),
                  child: Text(name),
                ),
            ],
          ),
          Text('EWUmate ${ref.watch(appVersionProvider).value ?? ''}', style: EwuText.caption(c.textMuted)),
        ],
      ),
    );
  }

  Widget _messages(BuildContext context) {
    final c = context.ewuColors;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(EwuSpace.lg, EwuSpace.xs, EwuSpace.sm, EwuSpace.xs),
            child: Row(
              children: [
                Expanded(child: Text('My feedback and replies', style: EwuText.title(c.textPrimary))),
                TextButton(
                  onPressed: () => setState(() {
                    _history = false;
                    _problem = null;
                  }),
                  child: const Text('Write'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ref.watch(myFeedbackProvider).when(
                  skipLoadingOnRefresh: true,
                  loading: () => const EwuLoading(),
                  error: (e, _) => SingleChildScrollView(
                    child: EwuEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load your messages',
                      subtitle: AuthErrorUtils.getFriendlyMessage(e),
                      actionLabel: 'Try again',
                      onAction: () => ref.invalidate(myFeedbackProvider),
                    ),
                  ),
                  data: (list) => list.isEmpty
                      ? const SingleChildScrollView(
                          child: EwuEmptyState(
                            icon: Icons.forum_outlined,
                            title: 'Nothing sent yet',
                            subtitle: 'What you send, and our answer, will be here.',
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(EwuSpace.lg, 0, EwuSpace.lg, EwuSpace.lg),
                          children: [for (final item in list) _thread(c, item)],
                        ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _thread(EwuColors c, Map<String, dynamic> item) {
    final id = '${item['id']}', open = _open == id;
    final replies = [for (final r in item['feedback_comments'] as List? ?? const []) Map<String, dynamic>.from(r as Map)];
    final answered = replies.isNotEmpty && replies.last['is_admin'] == true;
    final (state, color) = switch ('${item['status'] ?? 'pending'}') {
      'resolved' => ('Solved', c.success),
      'in_progress' => ('Working on it', c.accent),
      'ignored' => ('Closed', c.textSecondary),
      _ => answered ? ('Answered', c.accent) : ('Sent', c.warning),
    };
    final at = DateTime.tryParse('${item['created_at'] ?? ''}')?.toLocal();
    return EwuGroup(
      color: c.bg,
      margin: const EdgeInsets.only(bottom: EwuSpace.sm),
      children: [
        InkWell(
          onTap: () => setState(() {
            _open = open ? null : id;
            _reply.clear();
            _problem = null;
          }),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${item['message'] ?? ''}',
                    maxLines: open ? null : 2,
                    overflow: open ? null : TextOverflow.ellipsis,
                    style: EwuText.body(c.textPrimary, weight: FontWeight.w500)),
                const SizedBox(height: EwuSpace.xxs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          if (at != null) DateFormat('d MMM yyyy').format(at),
                          if (replies.isNotEmpty) '${replies.length} ${replies.length == 1 ? 'reply' : 'replies'}',
                        ].join(', '),
                        style: EwuText.label(c.textSecondary, weight: FontWeight.w400),
                      ),
                    ),
                    Text(state, style: EwuText.label(color, weight: FontWeight.w500)),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in replies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: EwuSpace.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r['is_admin'] == true ? 'EWUmate' : 'You',
                            style: EwuText.label(r['is_admin'] == true ? c.accent : c.textSecondary)),
                        Text('${r['comment'] ?? ''}', style: EwuText.body(c.textPrimary)),
                      ],
                    ),
                  ),
                TextField(
                  controller: _reply,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  style: EwuText.body(c.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Write back',
                    suffixIcon: IconButton(
                      tooltip: 'Send',
                      icon: _busy
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(Icons.send_rounded, color: c.accent),
                      onPressed: _busy ? null : () => _answer(id),
                    ),
                  ),
                ),
                if (_problem != null) _problemLine(c),
              ],
            ),
          ),
      ],
    );
  }
}
