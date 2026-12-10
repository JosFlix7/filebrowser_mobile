import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../data/preferences_store.dart';
import '../../library/library.dart';
import '../error_display.dart';
import '../library_controller.dart';
import '../library_folders.dart';
import '../preview_cache.dart';
import 'gallery_album_screen.dart';
import 'gallery_sort_button.dart';

/// Gallery tab: an empty prompt until a folder is indexed, then album tiles.
class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final loc = AppLocalizations.of(context);
    if (!library.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final indexing = library.busy && library.scanKind == LibraryKind.gallery;
    if (library.galleryRoots.isEmpty) {
      if (indexing) {
        return Scaffold(
          appBar: AppBar(title: Text(loc.navGallery)),
          body: LibraryIndexing(
            message: libraryScanMessage(loc, library, LibraryKind.gallery),
          ),
        );
      }
      return Column(
        children: [
          if (library.failureFor(LibraryKind.gallery) case final failure?)
            LibraryFailureNotice(message: failure),
          Expanded(
            child: LibraryEmpty(
              message: loc.galleryPlaceholder,
              hint: loc.galleryEmptyHint,
              onAdd: () => addLibraryFolders(context, LibraryKind.gallery),
            ),
          ),
        ],
      );
    }
    return const _AlbumGrid();
  }
}

class _AlbumGrid extends StatefulWidget {
  const _AlbumGrid();

  @override
  State<_AlbumGrid> createState() => _AlbumGridState();
}

class _AlbumGridState extends State<_AlbumGrid> {
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (context.read<LibraryController>().galleryAlbums != null) return;
    unawaited(_load());
  }

  Future<void> _load() {
    return context.read<LibraryController>().ensureGalleryAlbums();
  }

  Future<void> _refresh() async {
    final library = context.read<LibraryController>();
    try {
      await library.refreshKind(LibraryKind.gallery);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    if (!mounted) return;
    await _load();
  }

  Future<void> _toggleOrder() async {
    final prefs = context.read<PreferencesStore>();
    await prefs.setGalleryNewestFirst(!prefs.galleryNewestFirst);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final library = context.watch<LibraryController>();
    final newestFirst = context.read<PreferencesStore>().galleryNewestFirst;
    final stored = library.galleryAlbums;
    final indexing = library.busy && library.scanKind == LibraryKind.gallery;
    final albums = stored == null
        ? null
        : sortGalleryAlbums(stored, newestFirst: newestFirst);
    final failure = library.failureFor(LibraryKind.gallery);
    return Scaffold(
      appBar: AppBar(
        title: Text(loc.navGallery),
        actions: [
          GallerySortButton(newestFirst: newestFirst, onPressed: _toggleOrder),
          IconButton(
            tooltip: loc.libraryManageFolders,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const LibraryRootsPage(kind: LibraryKind.gallery),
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
          if (indexing && albums != null && albums.isNotEmpty)
            LibraryScanBanner(
              message: libraryScanMessage(loc, library, LibraryKind.gallery),
            ),
          if (failure != null) LibraryFailureNotice(message: failure),
          Expanded(child: _body(loc, albums, indexing)),
        ],
      ),
    );
  }

  Widget _body(
    AppLocalizations loc,
    List<GalleryAlbum>? albums,
    bool indexing,
  ) {
    if (albums == null || (indexing && albums.isEmpty)) {
      if (!indexing) return const Center(child: CircularProgressIndicator());
      return LibraryIndexing(
        message: libraryScanMessage(
          loc,
          context.read<LibraryController>(),
          LibraryKind.gallery,
        ),
      );
    }
    if (albums.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Center(child: Text(loc.galleryPlaceholder)),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.78,
        ),
        itemCount: albums.length,
        itemBuilder: (context, index) {
          final album = albums[index];
          return _AlbumTile(
            album: album,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GalleryAlbumScreen(album: album),
                ),
              );
              if (mounted) await _refresh();
            },
          );
        },
      ),
    );
  }
}

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({required this.album, required this.onTap});

  final GalleryAlbum album;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final client = context.watch<AuthController>().client;
    final cover = album.coverPath;
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: cover == null || client == null
                ? const ColoredBox(
                    color: Colors.black12,
                    child: Icon(Icons.photo_outlined),
                  )
                : CachedNetworkImage(
                    imageUrl: client
                        .previewUri(cover, source: album.source)
                        .toString(),
                    httpHeaders: client.authHeaders,
                    cacheManager: previewCache,
                    cacheKey: previewCacheKey(
                      source: album.source,
                      path: cover,
                      size: album.coverSize ?? 0,
                      modified: album.coverModified,
                      previewSize: previewSizeSmall,
                    ),
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        const Icon(Icons.photo_outlined),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          Text(
            loc.galleryItemCount(album.itemCount),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
