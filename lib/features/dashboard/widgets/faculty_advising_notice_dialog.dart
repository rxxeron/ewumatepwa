import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';

/// First-time login popup shown until Dec 5, 2026 (inclusive) letting students
/// know they can check live faculty names, sections, timings & Advising Sniper.
class FacultyAdvisingNoticeDialog extends StatelessWidget {
  const FacultyAdvisingNoticeDialog({super.key});

  static const String _seenKey = 'ewumate_dec5_faculty_advising_notice_v1';

  static Future<void> showIfEligible(BuildContext context) async {
    final now = DateTime.now();
    if (!now.isBefore(DateTime(2026, 12, 6))) return;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seenKey) == true) return;
    await prefs.setBool(_seenKey, true);

    if (!context.mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const FacultyAdvisingNoticeDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ewuColors;
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(EwuRadius.card),
        side: BorderSide(color: colors.primaryCyan.withValues(alpha: 0.4)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.primaryCyan.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.school_rounded, color: colors.primaryCyan, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Faculty List & Advising Live',
              style: GoogleFonts.sora(
                color: colors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        'Check live faculty names, sections, timings, and seat counts for advising until Dec 5 — and queue your preferred faculty combinations in Advising Sniper.',
        style: EwuText.body(colors.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Later', style: EwuText.label(colors.textMuted)),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.rocket_launch_rounded, size: 16),
          label: const Text('Check Faculty List'),
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.primaryCyan,
            foregroundColor: colors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(EwuRadius.chip)),
          ),
          onPressed: () {
            Navigator.of(context).pop();
            context.push('/advising-sniper');
          },
        ),
      ],
    );
  }
}
