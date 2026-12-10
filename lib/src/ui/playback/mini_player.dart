import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../playback/playback_controller.dart';
import '../cover_art.dart';
import '../preview_cache.dart';

/// Persistent queue summary, or the three now-playing actions.
class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({
    super.key,
    required this.onOpen,
  });

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackController>();
    final track = playback.current;
    if (track == null) return const SizedBox.shrink();
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    final total = playback.duration.inMicroseconds;
    final fraction = total <= 0
        ? 0.0
        : (playback.position.inMicroseconds / total).clamp(0.0, 1.0);
    final loc = AppLocalizations.of(context);
    return Material(
      elevation: 2,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onOpen,
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity < -200) {
                unawaited(playback.skipNext());
              } else if (velocity > 200) {
                unawaited(playback.skipPrevious());
              }
            },
            child: SizedBox(
              height: 64,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: CoverArt(
                      art: track.albumArt,
                      headers: headers,
                      cacheKey: networkCoverCacheKey(
                        art: track.albumArt,
                        source: track.source,
                        path: track.path,
                        size: track.size,
                        modified: track.modified,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          track.album,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: playback.playing
                        ? loc.actionPause
                        : loc.musicPlayInOrder,
                    onPressed: () => unawaited(playback.playPause()),
                    icon:
                        Icon(playback.playing ? Icons.pause : Icons.play_arrow),
                  ),
                ],
              ),
            ),
          ),
          LinearProgressIndicator(value: fraction),
        ],
      ),
    );
  }
}

class NowPlayingActions extends StatelessWidget {
  const NowPlayingActions({
    super.key,
    required this.onBackToList,
    required this.onMusicHome,
    required this.onSearch,
  });

  final VoidCallback onBackToList;
  final VoidCallback onMusicHome;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Material(
      child: SizedBox(
        height: 48,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              tooltip: loc.musicBackToList,
              onPressed: onBackToList,
              icon: const Icon(Icons.playlist_play),
            ),
            IconButton(
              tooltip: loc.musicLibraryHome,
              onPressed: onMusicHome,
              icon: const Icon(Icons.library_music),
            ),
            IconButton(
              tooltip: loc.musicGlobalSearch,
              onPressed: onSearch,
              icon: const Icon(Icons.search),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown above the section bar. Height stays zero until a queue exists.
class QueueSlot extends StatelessWidget {
  const QueueSlot({
    super.key,
    required this.showRouteActions,
    required this.onOpenNowPlaying,
    required this.onBackToList,
    required this.onMusicHome,
    required this.onSearch,
  });

  final bool showRouteActions;
  final VoidCallback onOpenNowPlaying;
  final VoidCallback onBackToList;
  final VoidCallback onMusicHome;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<PlaybackController>();
    if (!playback.hasQueue) return const SizedBox.shrink();
    if (showRouteActions) {
      return NowPlayingActions(
        onBackToList: onBackToList,
        onMusicHome: onMusicHome,
        onSearch: onSearch,
      );
    }
    return MiniPlayerBar(onOpen: onOpenNowPlaying);
  }
}
