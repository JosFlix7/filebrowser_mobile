import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../library/library.dart';
import '../../playback/playback_controller.dart';
import '../cover_art.dart';
import '../preview_cache.dart';
import '../file_details_sheet.dart';
import '../library_controller.dart';
import '../media_resources.dart';
import '../music/music_actions.dart';
import '../music/music_sections.dart';
import 'spectrogram_seek_bar.dart';

class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final playback = context.watch<PlaybackController>();
    final track = playback.current;
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    return Scaffold(
      appBar: AppBar(title: Text(loc.musicNowPlaying)),
      body: track == null
          ? Center(child: Text(loc.musicNoSongs))
          : Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: CoverArt(
                          art: track.albumArt,
                          headers: headers,
                          iconSize: 72,
                          cacheKey: networkCoverCacheKey(
                            art: track.albumArt,
                            source: track.source,
                            path: track.path,
                            size: track.size,
                            modified: track.modified,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  track.title,
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                Text(track.artist, textAlign: TextAlign.center),
                Text(track.album, textAlign: TextAlign.center),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: track.favorite
                          ? loc.musicUnfavorite
                          : loc.musicFavorite,
                      onPressed: () => unawaited(playback.toggleFavorite()),
                      icon: Icon(
                        track.favorite ? Icons.favorite : Icons.favorite_border,
                      ),
                    ),
                    _NowPlayingMenu(track: track),
                  ],
                ),
                Text(playback.queueLabel),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: loc.musicSeekBack,
                      onPressed: () => unawaited(
                        playback.seekBy(const Duration(seconds: -10)),
                      ),
                      icon: const Icon(Icons.replay_10),
                    ),
                    IconButton(
                      tooltip: loc.musicPrevious,
                      onPressed: () => unawaited(playback.skipPrevious()),
                      icon: const Icon(Icons.skip_previous),
                    ),
                    IconButton(
                      tooltip: playback.playing
                          ? loc.actionPause
                          : loc.musicPlayInOrder,
                      onPressed: () => unawaited(playback.playPause()),
                      iconSize: 48,
                      icon: Icon(
                        playback.playing
                            ? Icons.pause_circle
                            : Icons.play_circle,
                      ),
                    ),
                    IconButton(
                      tooltip: loc.musicNext,
                      onPressed: () => unawaited(playback.skipNext()),
                      icon: const Icon(Icons.skip_next),
                    ),
                    IconButton(
                      tooltip: loc.musicSeekForward,
                      onPressed: () => unawaited(
                        playback.seekBy(const Duration(seconds: 10)),
                      ),
                      icon: const Icon(Icons.forward_10),
                    ),
                  ],
                ),
                SpectrogramSeekBar(
                  position: playback.position,
                  duration: playback.duration,
                  sessionId: playback.androidSessionId,
                  onSeek: (position) => unawaited(playback.seek(position)),
                ),
                PlaybackTimeRow(
                  position: playback.position,
                  duration: playback.duration,
                  quality: playback.qualityLabel,
                ),
                const SizedBox(height: 8),
              ],
            ),
    );
  }
}

class _NowPlayingMenu extends StatelessWidget {
  const _NowPlayingMenu({required this.track});

  final MusicTrack track;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return PopupMenuButton<String>(
      tooltip: loc.browserMoreOptionsTooltip,
      onSelected: (choice) => unawaited(_run(context, choice)),
      itemBuilder: (_) => [
        PopupMenuItem(value: 'playlist', child: Text(loc.musicAddToPlaylist)),
        PopupMenuItem(value: 'info', child: Text(loc.actionDetails)),
        PopupMenuItem(value: 'album', child: Text(loc.musicGoToAlbum)),
        PopupMenuItem(value: 'folder', child: Text(loc.musicGoToFolder)),
      ],
    );
  }

  Future<void> _run(BuildContext context, String choice) async {
    switch (choice) {
      case 'playlist':
        await showAddToPlaylist(context, [track.id]);
      case 'info':
        final client = context.read<AuthController>().client;
        if (client == null || !context.mounted) return;
        await FileDetailsSheet.show(
          context,
          resource: resourceFromTrack(track),
          client: detachedFileBrowserClient(client, source: track.source),
        );
      case 'album':
        if (!context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AlbumTracksScreen(
              album: track.album,
              artist: track.artist,
            ),
          ),
        );
      case 'folder':
        if (!context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MusicFolderPage(
              source: track.source,
              path: track.folderPath,
            ),
          ),
        );
    }
  }
}
