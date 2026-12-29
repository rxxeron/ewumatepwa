import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../../core/theme/ewu_theme_extension.dart';
import '../../../../../core/theme/ewu_tokens.dart';
import '../../../../../core/widgets/primitives/ewu_badge.dart';

class SniperAutomationTab extends StatelessWidget {
  const SniperAutomationTab({
    super.key,
    required this.jobState,
    required this.autoAdvisingOptIn,
    required this.countdownString,
    required this.advisingStartTime,
    required this.combosCount,
    required this.isSavingToCloud,
    required this.enrolledResults,
    required this.courseResults,
    required this.consoleLogs,
    required this.onToggleAutoOptIn,
    required this.onPickDateTime,
    required this.onViewCombos,
    required this.onSaveToDb,
    required this.onStartManual,
    required this.onCancel,
  });

  final String jobState;
  final bool autoAdvisingOptIn;
  final String countdownString;
  /// Null until the student has set one.
  final DateTime? advisingStartTime;
  final int combosCount;
  final bool isSavingToCloud;
  final Map<String, dynamic> enrolledResults;
  final Map<String, dynamic> courseResults;
  final List<String> consoleLogs;
  final ValueChanged<bool> onToggleAutoOptIn;
  final VoidCallback onPickDateTime;
  final VoidCallback onViewCombos;
  final VoidCallback onSaveToDb;
  final VoidCallback onStartManual;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    final isArmed = jobState == 'ARMED' || jobState == 'DORMANT_STEALTH' || jobState == 'BURST_ACTIVE';

    return ListView(
      padding: const EdgeInsets.fromLTRB(EwuSpace.md, 8, EwuSpace.md, 100),
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(EwuRadius.card),
            border: Border.all(
              color: isArmed ? colors.accent : colors.borderSubtle,
              width: isArmed ? 1.5 : 1.0,
            ),
          ),
          child: Material(
            color: colors.surfaceRaised.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(EwuRadius.card),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(EwuSpace.md),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.rocket_launch_rounded, color: colors.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Automated & Manual Advising',
                      style: GoogleFonts.sora(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  EwuBadge(
                    label: jobState,
                    color: isArmed
                        ? colors.accent
                        : jobState == 'COMPLETED'
                            ? colors.success
                            : colors.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Queues your advising start time & $combosCount ranked combination(s). Your Student ID and encrypted portal password are stored with the plan so the server can sign in for you.',
                style: EwuText.caption(colors.textSecondary),
              ),
              const Divider(height: 18),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: colors.accent,
                title: Text(
                  'Enable Automated Advising',
                  style: GoogleFonts.sora(color: colors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  autoAdvisingOptIn
                      ? 'Armed in DB: auto-advising at your scheduled time (sends push notification if not done in 3 min).'
                      : 'Off: only saves choices. Turn on to arm in DB.',
                  style: EwuText.caption(colors.textSecondary),
                ),
                value: autoAdvisingOptIn,
                onChanged: onToggleAutoOptIn,
              ),
              ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          countdownString,
                          style: GoogleFonts.sora(color: colors.accent, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          advisingStartTime == null
                              ? 'Your time is in the advising notice of the university.'
                              : '${DateFormat('EEE d MMM yyyy, h:mm a').format(advisingStartTime!)}, Bangladesh time',
                          style: EwuText.caption(colors.textMuted),
                        ),
                      ],
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.edit_calendar_rounded, size: 16),
                      label: Text(advisingStartTime == null ? 'Set time' : 'Change', style: EwuText.label(colors.accent)),
                      onPressed: onPickDateTime,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.auto_awesome_mosaic_rounded, size: 16),
                      label: Text('View $combosCount Combos'),
                      onPressed: onViewCombos,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: isSavingToCloud
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.cloud_upload_rounded, size: 16),
                      label: const Text('Save to DB'),
                      onPressed: isArmed || isSavingToCloud ? null : onSaveToDb,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.success.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(EwuRadius.chip),
                  border: Border.all(color: colors.success.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.shield_rounded, color: colors.success, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Dedicated Azure Sniper: 0 portal requests until T-20s before your advising time, or trigger manually below.',
                        style: EwuText.caption(colors.success),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (jobState == 'BURST_ACTIVE')
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.stop_circle_rounded),
                    label: Text(
                      'STOP MANUAL ADVISING',
                      style: GoogleFonts.sora(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.error,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
                    ),
                    onPressed: onCancel,
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      'START ADVISING MANUALLY NOW',
                      style: GoogleFonts.sora(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.accentSecondary,
                      side: BorderSide(color: colors.accentSecondary, width: 1.4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
                    ),
                    onPressed: onStartManual,
                  ),
                ),
              if (courseResults.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Live Portal Responses', style: EwuText.label(colors.textPrimary, weight: FontWeight.bold)),
                const SizedBox(height: 6),
                ...courseResults.entries.map((e) {
                  final details = e.value is Map ? e.value as Map : const {};
                  final status = (details['status'] ?? 'FAILED').toString().toUpperCase();
                  final isSuccess = status == 'SUCCESS';
                  final sec = details['section']?.toString() ?? '';
                  final msg = (details['message'] ?? '').toString();
                  final statusColor = isSuccess ? colors.success : colors.error;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(EwuRadius.chip),
                      border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isSuccess ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                              color: statusColor,
                              size: 15,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${e.key}${sec.isNotEmpty ? " Sec $sec" : ""}',
                              style: EwuText.label(colors.textPrimary, weight: FontWeight.bold),
                            ),
                            const Spacer(),
                            EwuBadge(label: status, color: statusColor),
                          ],
                        ),
                        if (msg.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(msg, style: EwuText.caption(statusColor)),
                        ],
                      ],
                    ),
                  );
                }),
              ],
              if (enrolledResults.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Enrolled Courses', style: EwuText.label(colors.textPrimary, weight: FontWeight.bold)),
                const SizedBox(height: 6),
                ...enrolledResults.entries.map((e) {
                  final details = e.value is Map ? e.value as Map : const {};
                  final sec = details['section']?.toString() ?? e.value.toString();
                  final tier = details['tier']?.toString();
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: colors.success, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          '${e.key} Sec $sec${tier != null ? " (Tier $tier)" : ""} ENROLLED',
                          style: EwuText.label(colors.success, weight: FontWeight.bold),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              if (consoleLogs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Live Sniper Console', style: EwuText.label(colors.textPrimary, weight: FontWeight.bold)),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  height: 180,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(EwuRadius.chip),
                    border: Border.all(color: colors.borderSubtle),
                  ),
                  child: ListView.builder(
                    itemCount: consoleLogs.length,
                    itemBuilder: (_, idx) => Text(
                      consoleLogs[idx],
                      style: TextStyle(fontFamily: 'monospace', color: Colors.cyanAccent.shade100, fontSize: 11),
                    ),
                  ),
                ),
              ],
            ],
          ),
            ),
          ),
        ),
      ],
    );
  }
}
