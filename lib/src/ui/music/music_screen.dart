import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../library/library.dart';
import '../library_controller.dart';
import '../library_folders.dart';
import 'music_collections.dart';
import 'music_sections.dart';

/// Music tab home: an empty prompt, or the library menu.
class MusicScreen extends StatelessWidget {
  const MusicScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final loc = AppLocalizations.of(context);
    if (!library.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final indexing = library.busy && library.scanKind == LibraryKind.music;
    final failure = library.failureFor(LibraryKind.music);
    if (library.musicRoots.isEmpty) {
      if (indexing) {
        return Scaffold(
          appBar: AppBar(title: Text(loc.navMusic)),
          body: LibraryIndexing(
            message: libraryScanMessage(loc, library, LibraryKind.music),
          ),
        );
      }
      return Column(
        children: [
          if (failure != null) LibraryFailureNotice(message: failure),
          Expanded(
            child: LibraryEmpty(
              message: loc.musicPlaceholder,
              hint: loc.musicEmptyHint,
              onAdd: () => addLibraryFolders(context, LibraryKind.music),
            ),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(loc.navMusic),
        actions: [
          IconButton(
            tooltip: loc.libraryManageFolders,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const LibraryRootsPage(kind: LibraryKind.music),
                ),
              );
            },
            icon: const Icon(Icons.folder_outlined),
          ),
        ],
        bottom: indexing
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: Column(
        children: [
          if (indexing)
            LibraryScanBanner(
              message: libraryScanMessage(loc, library, LibraryKind.music),
            ),
          if (failure != null) LibraryFailureNotice(message: failure),
          Expanded(
            child: ListView(
              children: [
                _entry(
                  context,
                  Icons.music_note,
                  loc.musicAllSongs,
                  const AllSongsScreen(),
                ),
                _entry(
                  context,
                  Icons.folder,
                  loc.musicFolders,
                  const MusicFoldersScreen(),
                ),
                _entry(
                  context,
                  Icons.album,
                  loc.musicAlbums,
                  const AlbumGridScreen(),
                ),
                _entry(
                  context,
                  Icons.person,
                  loc.musicArtists,
                  const ArtistListScreen(),
                ),
                _entry(
                  context,
                  Icons.queue_music,
                  loc.musicPlaylists,
                  const PlaylistListScreen(),
                ),
                _entry(
                  context,
                  Icons.trending_up,
                  loc.musicMostPlayed,
                  const MostPlayedScreen(),
                ),
                _entry(
                  context,
                  Icons.favorite,
                  loc.musicFavorites,
                  const FavoritesScreen(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _entry(BuildContext context, IconData icon, String label, Widget page) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => page),
        );
      },
    );
  }
}
