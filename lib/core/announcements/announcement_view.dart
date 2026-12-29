import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart' as url_launcher;

import '../theme/ewu_theme_extension.dart';
import '../widgets/storage_image.dart';
import 'announcement.dart';

/// Opens an announcement link: app paths in the app, web addresses outside.
Future<void> openAnnouncementLink(BuildContext context, String link) async {
  final uri = Uri.tryParse(link);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    await url_launcher.launchUrl(uri, mode: url_launcher.LaunchMode.externalApplication);
  } else if (link.startsWith('/')) {
    await context.push(link);
  }
}

/// The one widget for every admin announcement: an image banner inline on the
/// dashboard, or the content of a popup dialog.
class AnnouncementView extends StatelessWidget {
  final Announcement announcement;

  /// Closes it (the banner's close button, the popup's "Not now").
  final VoidCallback onClose;

  /// Closes it for good on this device (popups only).
  final VoidCallback? onNeverAgain;

  /// Follows a link; defaults to [openAnnouncementLink].
  final void Function(String link)? onOpen;

  const AnnouncementView({
    super.key,
    required this.announcement,
    required this.onClose,
    this.onNeverAgain,
    this.onOpen,
  });

  void _open(BuildContext context, String link) =>
      onOpen != null ? onOpen!(link) : openAnnouncementLink(context, link);

  @override
  Widget build(BuildContext context) =>
      announcement.style == AnnouncementStyle.banner ? _banner(context) : _popup(context);

  Widget _image({double? height}) => StorageImage(
        announcement.imageUrl,
        width: double.infinity,
        height: height,
        fit: height == null ? BoxFit.fitWidth : BoxFit.cover,
      );

  Widget _banner(BuildContext context) {
    final colors = context.ewuColors;
    final link = announcement.link;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Stack(
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: link == null ? null : () => _open(context, link),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Semantics(label: announcement.title, image: true, child: _image()),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filled(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.65)),
                  icon: Icon(Icons.close, color: colors.textPrimary, size: 14),
                  onPressed: onClose,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _popup(BuildContext context) {
    final colors = context.ewuColors;
    final a = announcement;
    final link = a.link;
    final secondary = a.secondaryLink;
    return Dialog(
      backgroundColor: colors.surface,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.accent.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (a.imageUrl != null) _image(height: 160),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (a.badge != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        a.badge!.toUpperCase(),
                        style: GoogleFonts.inter(
                          color: colors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                  if (a.title != null)
                    Text(
                      a.title!,
                      style: GoogleFonts.sora(color: colors.textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  if (a.body != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      a.body!,
                      style: GoogleFonts.inter(color: colors.textSecondary, fontSize: 13, height: 1.45),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (a.buttonText != null)
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: colors.accent, foregroundColor: colors.bg),
                      onPressed: () {
                        onClose();
                        if (link != null) _open(context, link);
                      },
                      child: Text(a.buttonText!, style: GoogleFonts.sora(fontWeight: FontWeight.w700)),
                    ),
                  if (a.secondaryButtonText != null && secondary != null)
                    OutlinedButton(
                      onPressed: () {
                        onClose();
                        _open(context, secondary);
                      },
                      child: Text(a.secondaryButtonText!, style: GoogleFonts.sora(fontWeight: FontWeight.w600)),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (onNeverAgain != null)
                        TextButton(
                          onPressed: onNeverAgain,
                          child: Text("Don't show again", style: GoogleFonts.inter(color: colors.textMuted, fontSize: 12)),
                        )
                      else
                        const SizedBox.shrink(),
                      TextButton(
                        onPressed: onClose,
                        child: Text(
                          a.buttonText == null ? 'Got it' : 'Not now',
                          style: GoogleFonts.inter(color: colors.textSecondary, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
