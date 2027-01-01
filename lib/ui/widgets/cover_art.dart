import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/track.dart';
import '../../core/models/webdav_config.dart';

class CoverArt extends StatelessWidget {
  final Track? track;
  final WebDavConfig config;
  final double size;
  final double borderRadius;
  final String? fallbackUrl;

  const CoverArt({
    super.key,
    this.track,
    required this.config,
    this.size = 52,
    this.borderRadius = 12,
    this.fallbackUrl,
  });

  @override
  Widget build(BuildContext context) {
    Widget child = _placeholder();

    if (track?.localCoverPath != null &&
        File(track!.localCoverPath!).existsSync()) {
      child = Image.file(
        File(track!.localCoverPath!),
        key: ValueKey('file_${track!.localCoverPath}_${track!.updatedAt}'),
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    } else if (track?.coverRemotePath != null && config.isValid) {
      final url = config.buildUrl(track!.coverRemotePath!);
      child = CachedNetworkImage(
        imageUrl: url,
        cacheKey: '${url}_${track!.updatedAt}',
        httpHeaders: config.authHeaders,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => _placeholder(),
        errorWidget: (_, _, _) => _tryFallbackUrl(),
      );
    } else {
      child = _tryFallbackUrl();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
  }

  Widget _tryFallbackUrl() {
    final url = track?.coverUrl ?? fallbackUrl;
    if (url != null && url.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: url,
        cacheKey: '${url}_${track?.updatedAt ?? 0}',
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => _placeholder(),
        errorWidget: (_, _, _) => _placeholder(),
      );
    }
    return _placeholder();
  }

  Widget _placeholder() {
    return Image.asset(
      'assets/images/logo.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
    );
  }
}
