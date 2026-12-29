import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../../core/theme/ewu_theme_extension.dart';

/// The chosen screenshot, large, to check that it can be read.
void showProofPreview(BuildContext context, Uint8List bytes) => showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Padding(padding: EdgeInsets.all(48), child: Text('This picture cannot be shown.')),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton.filled(
                tooltip: 'Close',
                style: IconButton.styleFrom(backgroundColor: context.ewuColors.surface),
                icon: Icon(Icons.close_rounded, color: context.ewuColors.textPrimary),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
