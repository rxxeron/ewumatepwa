import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../utils/storage_url.dart';

/// Network image for a stored image reference (see [StorageUrl]): loads the
/// live-project URL and, if that fails, the original one; [fallback] when
/// nothing loads or there is no image.
class StorageImage extends StatefulWidget {
  final String? source;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget fallback;

  /// Shown while loading (defaults to nothing).
  final Widget? placeholder;

  const StorageImage(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.fallback = const SizedBox.shrink(),
    this.placeholder,
  });

  @override
  State<StorageImage> createState() => _StorageImageState();
}

class _StorageImageState extends State<StorageImage> {
  int _attempt = 0;

  @override
  void didUpdateWidget(StorageImage old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _attempt = 0;
  }

  @override
  Widget build(BuildContext context) {
    final urls = StorageUrl.candidates(widget.source);
    if (_attempt >= urls.length) return widget.fallback;
    final last = _attempt + 1 >= urls.length;
    return CachedNetworkImage(
      key: ValueKey(urls[_attempt]),
      imageUrl: urls[_attempt],
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      placeholder: widget.placeholder == null ? null : (context, url) => widget.placeholder!,
      errorWidget: (context, url, error) {
        if (last) return widget.fallback;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _attempt++);
        });
        return widget.placeholder ?? const SizedBox.shrink();
      },
    );
  }
}

/// Circular avatar for a stored image reference, initials/icon [placeholder]
/// when there is no image or it fails to load.
class StorageAvatar extends StatelessWidget {
  final String? source;
  final double radius;
  final Widget placeholder;
  final Color? backgroundColor;

  const StorageAvatar({
    super.key,
    required this.source,
    required this.radius,
    required this.placeholder,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: ClipOval(
        child: StorageImage(
          source,
          width: radius * 2,
          height: radius * 2,
          fallback: Center(child: placeholder),
        ),
      ),
    );
  }
}
