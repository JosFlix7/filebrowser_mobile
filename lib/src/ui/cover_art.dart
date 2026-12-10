import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'preview_cache.dart';

/// Album or track cover. [art] is an http(s) URL or a file saved by the index.
///
/// [cacheKey] is used only for an http(s) URL. It should be
/// [networkCoverCacheKey] so a changed track does not keep the old cover.
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.art,
    this.headers = const {},
    this.cacheKey,
    this.icon = Icons.album,
    this.iconSize = 28,
  });

  final String? art;
  final Map<String, String> headers;
  final String? cacheKey;
  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final value = art;
    if (value == null || value.isEmpty) return _fallback(context);
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return CachedNetworkImage(
        imageUrl: value,
        httpHeaders: headers.isEmpty ? null : headers,
        cacheManager: previewCache,
        cacheKey: cacheKey,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => _fallback(context),
        placeholder: (_, __) => _fallback(context),
      );
    }
    return Image.file(
      File(value),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => _fallback(context),
    );
  }

  Widget _fallback(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(child: Icon(icon, size: iconSize)),
    );
  }
}
