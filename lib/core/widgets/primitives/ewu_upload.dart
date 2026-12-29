import 'package:flutter/material.dart';

import '../../theme/ewu_theme_extension.dart';
import '../../theme/ewu_tokens.dart';
import 'ewu_surface_card.dart';

/// The dashed box that opens the file picker.
class EwuUploadBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final double height;
  final VoidCallback? onTap;
  const EwuUploadBox({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.height = 148,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Semantics(
      button: true,
      child: CustomPaint(
        painter: _Dashes(c.textMuted.withValues(alpha: 0.6)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(EwuRadius.card),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
              child: Padding(
                padding: const EdgeInsets.all(EwuSpace.lg),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 32, color: c.accent),
                    const SizedBox(height: EwuSpace.sm),
                    Text(title, textAlign: TextAlign.center, style: EwuText.body(c.textPrimary, weight: FontWeight.w600)),
                    const SizedBox(height: EwuSpace.xxs),
                    Text(subtitle, textAlign: TextAlign.center, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dashes extends CustomPainter {
  final Color color;
  const _Dashes(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final box = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(EwuRadius.card)));
    for (final m in box.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), line);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// The picture that fits a kind of file.
IconData fileIcon(String name) => switch (name.split('.').last.toLowerCase()) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'ppt' || 'pptx' || 'odp' || 'key' => Icons.slideshow_rounded,
      'jpg' || 'jpeg' || 'png' || 'gif' || 'webp' || 'heic' => Icons.image_outlined,
      'xls' || 'xlsx' || 'csv' => Icons.table_chart_outlined,
      'zip' || 'rar' || '7z' => Icons.folder_zip_outlined,
      'mp4' || 'mkv' || 'mov' => Icons.play_circle_outline_rounded,
      'c' || 'cpp' || 'py' || 'java' || 'js' || 'ipynb' || 'm' || 'asm' => Icons.code_rounded,
      _ => Icons.description_outlined,
    };

/// "2.4 MB"
String fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  final mb = bytes / (1024 * 1024);
  return '${mb < 10 ? mb.toStringAsFixed(1) : mb.round()} MB';
}

/// A chosen file, with a cross to take it out again.
class EwuFileCard extends StatelessWidget {
  final String name;
  final int size;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;

  /// Shows a moving line while this file is being sent.
  final bool sending;

  /// More about this file, below it.
  final Widget? child;
  const EwuFileCard({
    super.key,
    required this.name,
    required this.size,
    this.onRemove,
    this.onTap,
    this.sending = false,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return EwuSurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(fileIcon(name), color: c.accent, size: 24),
              const SizedBox(width: EwuSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: EwuText.body(c.textPrimary, weight: FontWeight.w600).copyWith(height: 1.3)),
                    Text(sending ? 'Sending' : fileSize(size), style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Remove $name',
                  icon: Icon(Icons.close_rounded, size: 20, color: c.textSecondary),
                  onPressed: onRemove,
                ),
            ],
          ),
          if (sending) ...[
            const SizedBox(height: EwuSpace.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 6,
                color: c.accent,
                backgroundColor: c.surfaceRaised,
                value: MediaQuery.disableAnimationsOf(context) ? 0.6 : null,
              ),
            ),
          ],
          if (child != null) ...[const SizedBox(height: EwuSpace.sm), child!],
        ],
      ),
    );
  }
}
