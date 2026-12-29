import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/ewu_theme_extension.dart';
import '../../attendance/portal_attendance.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/utils/normalize.dart';
import '../../../core/providers/academic_providers.dart';
import '../../../core/data/repos/local_writer.dart';

/// Dashboard card for class attendance.
///
/// First time: asks whether to sync attendance from the EWU portal or mark it by
/// hand. Portal: a one-tap Sync button (the login is set up once and kept on the
/// device). Manual: the usual "were you there?" prompts, with a small link back to sync.
class AttendanceSyncCard extends ConsumerStatefulWidget {
  /// Called after a sync wrote attendance, so the dashboard can refresh.
  final VoidCallback onSynced;
  const AttendanceSyncCard({super.key, required this.onSynced});

  @override
  ConsumerState<AttendanceSyncCard> createState() => _AttendanceSyncCardState();
}

class _AttendanceSyncCardState extends ConsumerState<AttendanceSyncCard> {
  bool _loaded = false;
  AttendanceMode? _mode;
  bool _hasLogin = false;
  DateTime? _lastSync;
  bool _syncing = false;

  PortalAttendanceService get _svc => ref.read(portalAttendanceServiceProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mode = await _svc.mode();
    final hasLogin = await _svc.hasCredentials();
    final last = await _svc.lastSync();
    if (!mounted) return;
    setState(() {
      _mode = mode;
      _hasLogin = hasLogin;
      _lastSync = last;
      _loaded = true;
    });
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? context.ewuColors.error : context.ewuColors.success,
    ));
  }

  Future<void> _sync({String? id, String? password}) async {
    setState(() => _syncing = true);
    try {
      final r = await _svc.sync(studentId: id, password: password);
      if (id != null && password != null) await _svc.saveCredentials(id, password);
      await _svc.setMode(AttendanceMode.portal);
      widget.onSynced();
      _toast(r.courses == 0
          ? 'No attendance on the portal yet${r.semesterName != null ? ' for ${r.semesterName}' : ''}.'
          : 'Attendance synced: ${r.sessions} classes in ${r.courses} courses.');
    } catch (e) {
      if (id != null) rethrow; // the setup sheet shows the error and stays open
      _toast('$e', error: true);
    } finally {
      if (mounted) setState(() => _syncing = false);
      await _load();
    }
  }

  Future<void> _setup() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ewuColors.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _PortalLoginSheet(
        savedId: _svc.savedStudentId(),
        onSubmit: (id, pw) => _sync(id: id, password: pw),
      ),
    );
    if (ok == true) await _load();
  }

  Future<void> _useManual() async {
    await _svc.setMode(AttendanceMode.manual);
    await _load();
    _toast('You will mark attendance yourself.');
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    // Nothing to attend: no question and no sync button.
    final current = normSemester(ref.watch(currentSemesterCodeProvider).value);
    final enrolled = ref.watch(localRowsProvider(('enrollments', null))).value ?? const [];
    if (!enrolled.any((e) => normSemester(e['semester_code'] as String?) == current)) {
      return const SizedBox.shrink();
    }
    final c = context.ewuColors;

    // Manual: only a small way back to portal sync.
    if (_mode == AttendanceMode.manual) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: _syncing ? null : (_hasLogin ? () => _sync() : _setup),
          icon: const Icon(Icons.sync_rounded, size: 16),
          label: Text(_syncing ? 'Syncing…' : 'Sync attendance from portal'),
        ),
      );
    }

    final box = BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(EwuRadius.card),
    );
    final title = EwuText.body(c.textPrimary, weight: FontWeight.w600);
    final sub = EwuText.label(c.textSecondary, weight: FontWeight.w400);

    // First time: pick how attendance is kept.
    if (_mode == null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(18),
        decoration: box,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('How should we keep your attendance?', style: title),
          const SizedBox(height: 6),
          Text('Copy it from the EWU portal, or mark each class yourself.', style: sub),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: EwuPillButton(
                label: 'From portal',
                isLoading: _syncing,
                onPressed: _syncing ? null : _setup,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: EwuPillButton(
                label: 'Mark myself',
                onPressed: _syncing ? null : _useManual,
                variant: EwuButtonVariant.secondary,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
            ),
          ]),
        ]),
      );
    }

    // Portal mode: one-tap sync.
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: box,
      child: Row(children: [
        Icon(Icons.fact_check_rounded, color: c.primaryCyan, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Portal attendance', style: title),
            Text(
              !_hasLogin
                  ? 'Set up your portal login once'
                  : _lastSync == null
                      ? 'Not synced yet'
                      : 'Synced ${_ago(_lastSync!)}',
              style: sub,
            ),
          ]),
        ),
        _syncing
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : FilledButton.tonalIcon(
                onPressed: _hasLogin ? () => _sync() : _setup,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(_hasLogin ? 'Sync' : 'Set up'),
              ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert_rounded, color: c.secondaryText, size: 20),
          onSelected: (v) async {
            if (v == 'login') await _setup();
            if (v == 'manual') await _useManual();
            if (v == 'forget') {
              await _svc.forgetCredentials();
              await _load();
              _toast('Portal login removed.');
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'login', child: Text('Change portal login')),
            const PopupMenuItem(value: 'manual', child: Text('Mark attendance myself')),
            if (_hasLogin) const PopupMenuItem(value: 'forget', child: Text('Remove saved login')),
          ],
        ),
      ]),
    );
  }
}

class _PortalLoginSheet extends StatefulWidget {
  final Future<String?> savedId;
  final Future<void> Function(String id, String password) onSubmit;
  const _PortalLoginSheet({required this.savedId, required this.onSubmit});

  @override
  State<_PortalLoginSheet> createState() => _PortalLoginSheetState();
}

class _PortalLoginSheetState extends State<_PortalLoginSheet> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.savedId.then((v) {
      if (mounted && (v ?? '').isNotEmpty && _id.text.isEmpty) _id.text = v!;
    });
  }

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final id = _id.text.trim();
    final pw = _pw.text.trim();
    if (id.isEmpty || pw.isEmpty) {
      setState(() => _error = 'Enter your Student ID and portal password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(id, pw);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Portal login',
            style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: c.primaryText)),
        const SizedBox(height: 6),
        Text('Your password is not saved in the browser, so we ask again after you close the website.',
            style: GoogleFonts.inter(fontSize: 12, color: c.secondaryText)),
        const SizedBox(height: 14),
        TextField(
          controller: _id,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Student ID', hintText: '2023-1-60-001'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _pw,
          obscureText: _hide,
          decoration: InputDecoration(
            labelText: 'Portal password',
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: GoogleFonts.inter(fontSize: 12, color: c.error)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save and sync'),
        ),
      ]),
    );
  }
}
