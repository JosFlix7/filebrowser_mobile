import 'package:flutter/material.dart';

import '../../library/library_models.dart';
import '../../playback/queue_origin.dart';
import '../playback/now_playing_screen.dart';
import 'music_collections.dart';
import 'music_sections.dart';

const nowPlayingRouteName = 'now-playing';

Route<void> buildNowPlayingRoute() {
  return MaterialPageRoute<void>(
    settings: const RouteSettings(name: nowPlayingRouteName),
    builder: (_) => const NowPlayingScreen(),
  );
}

Route<void> buildGlobalSearchRoute() {
  return MaterialPageRoute<void>(
    builder: (_) => const MusicSearchScreen(),
  );
}

/// The screen that produced [origin], so now-playing can return to that list.
Widget screenForOrigin(QueueOrigin origin) {
  return switch (origin) {
    AllSongsOrigin() => const AllSongsScreen(),
    FolderOrigin(:final source, :final path) => FolderSongsScreen(
        source: source,
        path: path,
      ),
    FoldersOrigin(:final roots) => RootSongsScreen(roots: roots),
    AlbumsOrigin() => const AlbumGridScreen(),
    AlbumOrigin(:final album, :final artist) => AlbumTracksScreen(
        album: album,
        artist: artist,
      ),
    ArtistsOrigin() => const ArtistListScreen(),
    ArtistOrigin(:final artist) => ArtistDetailScreen(artist: artist),
    PlaylistOrigin(:final id, :final name) => PlaylistTracksScreen(
        playlist: Playlist(id: id, name: name, createdMs: 0),
      ),
    PlaylistsOrigin() => const PlaylistListScreen(),
    MostPlayedOrigin() => const MostPlayedScreen(),
    FavoritesOrigin() => const FavoritesScreen(),
    SearchOrigin(:final query) => MusicSearchScreen(initialQuery: query),
  };
}

Route<void> routeForOrigin(QueueOrigin origin) {
  return MaterialPageRoute<void>(builder: (_) => screenForOrigin(origin));
}
