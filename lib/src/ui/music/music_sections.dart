import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../library/library.dart';
import '../../library/library_paths.dart';
import '../../playback/playback_rules.dart';
import '../../playback/queue_origin.dart';
import '../cover_art.dart';
import '../error_display.dart';
import '../library_controller.dart';
import '../preview_cache.dart';
import 'music_actions.dart';
import 'music_chrome.dart';

String? _albumCoverKey(MusicAlbumGroup album) {
  return networkCoverCacheKey(
    art: album.albumArt,
    source: album.artSource ?? '',
    path: album.artPath ?? '',
    size: album.artSize ?? 0,
    modified: album.artModified,
  );
}

class TrackSectionScreen extends StatefulWidget {
  const TrackSectionScreen({
    super.key,
    required this.title,
    required this.origin,
    required this.load,
    this.showPlayCount = false,
  });

  final String title;
  final QueueOrigin origin;
  final Future<List<MusicTrack>> Function(LibraryRepository repository) load;

  /// Most played passes true so each row shows its play count.
  final bool showPlayCount;

  @override
  State<TrackSectionScreen> createState() => _TrackSectionScreenState();
}

class _TrackSectionScreenState extends State<TrackSectionScreen>
    with MusicSection<TrackSectionScreen> {
  List<MusicTrack> _tracks = const [];
  var _loading = true;

  @override
  void initState() {
    super.initState();
    // Root zone so the SQLite read is not stuck in a widget-test fake async
    // zone. Same approach as the gallery album screen.
    Zone.root.scheduleMicrotask(() => unawaited(_load()));
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    final tracks =
        repository == null ? <MusicTrack>[] : await widget.load(repository);
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _loading = false;
    });
  }

  Future<void> _pull() async {
    try {
      await context.read<LibraryController>().refreshKind(LibraryKind.music);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    await _load();
  }

  List<MusicTrack> get _visible => filterTracks(_tracks, query);

  Future<void> _onMenu(MusicCommand command) async {
    switch (command) {
      case MusicCommand.search:
        toggleSearch();
      case MusicCommand.select:
        selection.begin();
      case MusicCommand.add:
        final ids = [
          for (final track in _visible)
            if (selection.isSelected(track.path)) track.id,
        ];
        await showAddToPlaylist(context, ids);
        if (mounted) selection.exit();
      case MusicCommand.remove:
      case MusicCommand.reorder:
      case MusicCommand.create:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final visible = _visible;
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    return PopScope(
      canPop: !selection.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) selection.exit();
      },
      child: MusicChrome(
        title: widget.title,
        selecting: selection.active,
        selectedCount: selection.count,
        onExitSelection: selection.exit,
        canPlay: visible.isNotEmpty,
        onPlay: () => unawaited(
          startQueue(context, tracks: visible, origin: widget.origin),
        ),
        onShuffle: () => unawaited(
          startQueue(
            context,
            tracks: visible,
            origin: widget.origin,
            shuffle: true,
          ),
        ),
        menu: sectionMenu(
          loc,
          canAdd: true,
          canDelete: false,
          canReorder: false,
          canCreate: false,
        ),
        onMenu: (command) => unawaited(_onMenu(command)),
        searching: searching,
        searchController: searchController,
        onQuery: (value) => setState(() => query = value),
        onRefresh: _pull,
        busy: context.watch<LibraryController>().busy,
        body: _loading
            ? const SizedBox.expand()
            : _trackList(visible, headers, (index) {
                unawaited(
                  startQueue(
                    context,
                    tracks: visible,
                    origin: widget.origin,
                    startIndex: index,
                  ),
                );
              }),
      ),
    );
  }

  Widget _trackList(
    List<MusicTrack> visible,
    Map<String, String> headers,
    void Function(int index) onOpen,
  ) {
    if (visible.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Center(child: Text(AppLocalizations.of(context).musicNoSongs)),
        ],
      );
    }
    return ListView.builder(
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final track = visible[index];
        return TrackTile(
          track: track,
          artHeaders: headers,
          showPlayCount: widget.showPlayCount,
          selected: selection.isSelected(track.path),
          onTap: () {
            if (selection.active) {
              selection.toggle(track.path);
            } else {
              onOpen(index);
            }
          },
          onLongPress: () => selection.enter(track.path),
        );
      },
    );
  }
}

class AllSongsScreen extends StatelessWidget {
  const AllSongsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return TrackSectionScreen(
      title: loc.musicAllSongs,
      origin: const AllSongsOrigin(),
      load: (repository) => repository.listTracks(),
    );
  }
}

class AlbumTracksScreen extends StatelessWidget {
  const AlbumTracksScreen({
    super.key,
    required this.album,
    required this.artist,
  });

  final String album;
  final String artist;

  @override
  Widget build(BuildContext context) {
    return TrackSectionScreen(
      title: album,
      origin: AlbumOrigin(album: album, artist: artist),
      load: (repository) async {
        final tracks = await repository.tracksForAlbum(
          album: album,
          artist: artist,
        );
        tracks.sort(compareAlbumTracks);
        return tracks;
      },
    );
  }
}

class MostPlayedScreen extends StatelessWidget {
  const MostPlayedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return TrackSectionScreen(
      title: AppLocalizations.of(context).musicMostPlayed,
      origin: const MostPlayedOrigin(),
      load: (repository) => repository.mostPlayed(),
      showPlayCount: true,
    );
  }
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return TrackSectionScreen(
      title: AppLocalizations.of(context).musicFavorites,
      origin: const FavoritesOrigin(),
      load: (repository) => repository.favorites(),
    );
  }
}

/// Flat list of every indexed song under [path], including subfolders.
///
/// Play and shuffle from the folder browser queue that same set. Back to
/// list opens this screen, not the folder browser.
class FolderSongsScreen extends StatelessWidget {
  const FolderSongsScreen({
    super.key,
    required this.source,
    required this.path,
  });

  final String source;
  final String path;

  @override
  Widget build(BuildContext context) {
    return TrackSectionScreen(
      title: pathBaseName(path),
      origin: FolderOrigin(source: source, path: path),
      load: (repository) => repository.tracksUnder(
        source: source,
        folderPath: path,
      ),
    );
  }
}

/// Flat list of songs under the folder-structure roots that built the queue.
class RootSongsScreen extends StatelessWidget {
  const RootSongsScreen({super.key, this.roots = const []});

  final List<FolderRoot> roots;

  @override
  Widget build(BuildContext context) {
    return TrackSectionScreen(
      title: AppLocalizations.of(context).musicFolders,
      origin: FoldersOrigin(roots),
      load: (repository) => tracksUnderRoots(repository, roots),
    );
  }
}

/// Tracks under [roots], in root order, without duplicates.
///
/// An empty [roots] list uses the stored music roots. It is not every song
/// in the library.
Future<List<MusicTrack>> tracksUnderRoots(
  LibraryRepository repository,
  List<FolderRoot> roots,
) async {
  final targets = roots.isNotEmpty
      ? roots
      : [
          for (final root
              in await repository.listRoots(kind: LibraryKind.music))
            FolderRoot(source: root.source, path: root.path),
        ];
  final seen = <int>{};
  final tracks = <MusicTrack>[];
  for (final root in targets) {
    final under = await repository.tracksUnder(
      source: root.source,
      folderPath: root.path,
    );
    for (final track in under) {
      if (seen.add(track.id)) tracks.add(track);
    }
  }
  return tracks;
}

class MusicFoldersScreen extends StatefulWidget {
  const MusicFoldersScreen({super.key});

  @override
  State<MusicFoldersScreen> createState() => _MusicFoldersScreenState();
}

class _MusicFoldersScreenState extends State<MusicFoldersScreen>
    with MusicSection<MusicFoldersScreen> {
  String? _signature;
  Map<String, List<MusicTrack>> _under = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final roots = context.read<LibraryController>().musicRoots;
    final signature = [for (final root in roots) root.id].join(',');
    if (signature == _signature) return;
    _signature = signature;
    // Root zone so the SQLite read is not stuck in a widget-test fake async
    // zone. Same approach as the gallery album screen.
    Zone.root.scheduleMicrotask(() {
      if (!mounted || _signature != signature) return;
      unawaited(_load(roots));
    });
  }

  Future<void> _load(List<LibraryRoot> roots) async {
    final signature = _signature;
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final next = <String, List<MusicTrack>>{};
    for (final root in roots) {
      next['${root.source}\n${root.path}'] = await repository.tracksUnder(
        source: root.source,
        folderPath: root.path,
      );
    }
    if (!mounted || signature != _signature) return;
    setState(() => _under = next);
  }

  List<MusicTrack> _queueFor(List<LibraryRoot> roots) {
    final seen = <int>{};
    final tracks = <MusicTrack>[];
    for (final root in roots) {
      final stored = _under['${root.source}\n${root.path}'] ?? const [];
      for (final track in stored) {
        if (seen.add(track.id)) tracks.add(track);
      }
    }
    return tracks;
  }

  Future<void> _play(List<LibraryRoot> roots, {required bool shuffle}) async {
    final tracks = _queueFor(roots);
    if (tracks.isEmpty || !mounted) return;
    await startQueue(
      context,
      tracks: tracks,
      origin: FoldersOrigin([
        for (final root in roots)
          FolderRoot(source: root.source, path: root.path),
      ]),
      shuffle: shuffle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final roots = context.watch<LibraryController>().musicRoots;
    final needle = query.trim().toLowerCase();
    final visible = [
      for (final root in roots)
        if (needle.isEmpty ||
            pathBaseName(root.path).toLowerCase().contains(needle) ||
            root.path.toLowerCase().contains(needle))
          root,
    ];
    final tracks = _queueFor(visible);
    return MusicChrome(
      title: loc.musicFolders,
      selecting: false,
      selectedCount: 0,
      onExitSelection: () {},
      canPlay: tracks.isNotEmpty,
      onPlay: () => unawaited(_play(visible, shuffle: false)),
      onShuffle: () => unawaited(_play(visible, shuffle: true)),
      menu: sectionMenu(
        loc,
        canAdd: false,
        canDelete: false,
        canReorder: false,
        canCreate: false,
        canSelect: false,
      ),
      onMenu: (command) {
        if (command == MusicCommand.search) toggleSearch();
      },
      searching: searching,
      searchController: searchController,
      onQuery: (value) => setState(() => query = value),
      body: ListView(
        children: [
          for (final root in visible)
            ListTile(
              leading: const Icon(Icons.folder),
              title: Text(pathBaseName(root.path)),
              subtitle: Text(root.path),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MusicFolderPage(
                      source: root.source,
                      path: root.path,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class MusicFolderPage extends StatefulWidget {
  const MusicFolderPage({
    super.key,
    required this.source,
    required this.path,
  });

  final String source;
  final String path;

  @override
  State<MusicFolderPage> createState() => _MusicFolderPageState();
}

class _MusicFolderPageState extends State<MusicFolderPage>
    with MusicSection<MusicFolderPage> {
  List<MusicFolder> _folders = const [];
  List<MusicTrack> _tracks = const [];
  List<MusicTrack> _under = const [];

  @override
  void initState() {
    super.initState();
    // Root zone so the SQLite read is not stuck in a widget-test fake async
    // zone. Same approach as the gallery album screen.
    Zone.root.scheduleMicrotask(() => unawaited(_load()));
  }

  @override
  void didUpdateWidget(MusicFolderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source == widget.source && oldWidget.path == widget.path) {
      return;
    }
    Zone.root.scheduleMicrotask(() => unawaited(_load()));
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final folders = await repository.childFolders(
      source: widget.source,
      folderPath: widget.path,
    );
    final tracks = await repository.tracksInFolder(
      source: widget.source,
      folderPath: widget.path,
    );
    final under = await repository.tracksUnder(
      source: widget.source,
      folderPath: widget.path,
    );
    if (!mounted) return;
    setState(() {
      _folders = folders;
      _tracks = tracks;
      _under = under;
    });
  }

  Future<void> _pull() async {
    try {
      await context.read<LibraryController>().refreshKind(LibraryKind.music);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    await _load();
  }

  List<MusicTrack> get _visibleTracks => filterTracks(_tracks, query);

  List<MusicFolder> get _visibleFolders {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return _folders;
    return [
      for (final folder in _folders)
        if (folder.name.toLowerCase().contains(needle)) folder,
    ];
  }

  /// Direct tracks when this view has any. Otherwise every track under the
  /// folders currently shown, in folder-walk order.
  List<MusicTrack> _playbackTracks() {
    final direct = _visibleTracks;
    if (direct.isNotEmpty) return direct;
    final folders = _visibleFolders;
    if (folders.isEmpty) return const [];
    return [
      for (final track in _under)
        if (folders
            .any((folder) => pathIsInside(folder.path, track.folderPath)))
          track,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final tracks = _visibleTracks;
    final folders = _visibleFolders;
    final playback = _playbackTracks();
    final origin = FolderOrigin(source: widget.source, path: widget.path);
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    return PopScope(
      canPop: !selection.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) selection.exit();
      },
      child: MusicChrome(
        title: pathBaseName(widget.path),
        selecting: selection.active,
        selectedCount: selection.count,
        onExitSelection: selection.exit,
        canPlay: playback.isNotEmpty,
        onPlay: () => unawaited(
          startQueue(context, tracks: playback, origin: origin),
        ),
        onShuffle: () => unawaited(
          startQueue(
            context,
            tracks: playback,
            origin: origin,
            shuffle: true,
          ),
        ),
        menu: sectionMenu(
          loc,
          canAdd: true,
          canDelete: false,
          canReorder: false,
          canCreate: false,
        ),
        onMenu: (command) => unawaited(_onMenu(command, tracks)),
        searching: searching,
        searchController: searchController,
        onQuery: (value) => setState(() => query = value),
        onRefresh: _pull,
        busy: context.watch<LibraryController>().busy,
        body: ListView(
          children: [
            for (final folder in folders)
              ListTile(
                leading: const Icon(Icons.folder),
                title: Text(folder.name),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MusicFolderPage(
                        source: folder.source,
                        path: folder.path,
                      ),
                    ),
                  );
                },
              ),
            for (var i = 0; i < tracks.length; i++)
              TrackTile(
                track: tracks[i],
                artHeaders: headers,
                selected: selection.isSelected(tracks[i].path),
                onTap: () {
                  if (selection.active) {
                    selection.toggle(tracks[i].path);
                  } else {
                    unawaited(
                      startQueue(
                        context,
                        tracks: tracks,
                        origin: origin,
                        startIndex: i,
                      ),
                    );
                  }
                },
                onLongPress: () => selection.enter(tracks[i].path),
              ),
            if (folders.isEmpty && tracks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: Text(loc.musicNoSongs)),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _onMenu(MusicCommand command, List<MusicTrack> tracks) async {
    switch (command) {
      case MusicCommand.search:
        toggleSearch();
      case MusicCommand.select:
        selection.begin();
      case MusicCommand.add:
        await showAddToPlaylist(context, [
          for (final track in tracks)
            if (selection.isSelected(track.path)) track.id,
        ]);
        if (mounted) selection.exit();
      case MusicCommand.remove:
      case MusicCommand.reorder:
      case MusicCommand.create:
        break;
    }
  }
}

class AlbumGridScreen extends StatefulWidget {
  const AlbumGridScreen({super.key, this.artist});

  /// When set, only this artist's albums are shown and the title is the artist.
  final String? artist;

  @override
  State<AlbumGridScreen> createState() => _AlbumGridScreenState();
}

class _AlbumGridScreenState extends State<AlbumGridScreen>
    with MusicSection<AlbumGridScreen> {
  List<MusicAlbumGroup> _albums = const [];
  Set<String> _titleHits = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final albums = await repository.albumGroups(artist: widget.artist);
    albums.sort(compareAlbumGroups);
    if (!mounted) return;
    setState(() => _albums = albums);
  }

  Future<void> _pull() async {
    try {
      await context.read<LibraryController>().refreshKind(LibraryKind.music);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    await _load();
  }

  String _albumKey(MusicAlbumGroup album) =>
      '${album.artist}\u0000${album.album}';

  List<MusicAlbumGroup> get _visible {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return _albums;
    return [
      for (final album in _albums)
        if (album.album.toLowerCase().contains(needle) ||
            album.artist.toLowerCase().contains(needle) ||
            _titleHits.contains(_albumKey(album)))
          album,
    ];
  }

  Future<void> _collectTitleHits(String value) async {
    final needle = value.trim();
    if (needle.isEmpty) {
      if (_titleHits.isNotEmpty && mounted) {
        setState(() => _titleHits = const {});
      }
      return;
    }
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final hits = await repository.searchTracks(needle);
    if (!mounted || query.trim() != needle) return;
    setState(() {
      _titleHits = {for (final track in hits) _albumKeyFrom(track)};
    });
  }

  String _albumKeyFrom(MusicTrack track) =>
      '${track.artist}\u0000${track.album}';

  Future<List<MusicTrack>> _queueFor(List<MusicAlbumGroup> albums) async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return const [];
    final tracks = <MusicTrack>[];
    for (final album in albums) {
      final rows = await repository.tracksForAlbum(
        album: album.album,
        artist: album.artist,
      );
      rows.sort(compareAlbumTracks);
      tracks.addAll(rows);
    }
    return tracks;
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final albums = _visible;
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    final title = widget.artist ?? loc.musicAlbums;
    return MusicChrome(
      title: title,
      selecting: selection.active,
      selectedCount: selection.count,
      onExitSelection: selection.exit,
      canPlay: albums.isNotEmpty,
      onPlay: () => unawaited(_play(albums, shuffle: false)),
      onShuffle: () => unawaited(_play(albums, shuffle: true)),
      menu: sectionMenu(
        loc,
        canAdd: true,
        canDelete: false,
        canReorder: false,
        canCreate: false,
      ),
      onMenu: (command) => unawaited(_onMenu(command, albums)),
      searching: searching,
      searchController: searchController,
      onQuery: (value) {
        setState(() => query = value);
        unawaited(_collectTitleHits(value));
      },
      onRefresh: _pull,
      busy: context.watch<LibraryController>().busy,
      body: albums.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                Center(child: Text(loc.musicNoSongs)),
              ],
            )
          : GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.78,
              ),
              itemCount: albums.length,
              itemBuilder: (context, index) {
                final album = albums[index];
                final key = _albumKey(album);
                final selected = selection.isSelected(key);
                return InkWell(
                  onTap: () {
                    if (selection.active) {
                      selection.toggle(key);
                      return;
                    }
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AlbumTracksScreen(
                          album: album.album,
                          artist: album.artist,
                        ),
                      ),
                    );
                  },
                  onLongPress: () => selection.enter(key),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CoverArt(
                              art: album.albumArt,
                              headers: headers,
                              cacheKey: _albumCoverKey(album),
                            ),
                            if (selected)
                              const ColoredBox(
                                color: Color(0x66000000),
                                child: Icon(Icons.check_circle,
                                    color: Colors.white),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        album.album,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        album.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Future<void> _play(List<MusicAlbumGroup> albums,
      {required bool shuffle}) async {
    final tracks = await _queueFor(albums);
    if (!mounted) return;
    await startQueue(
      context,
      tracks: tracks,
      origin: widget.artist == null
          ? const AlbumsOrigin()
          : ArtistOrigin(widget.artist!),
      shuffle: shuffle,
    );
  }

  Future<void> _onMenu(
      MusicCommand command, List<MusicAlbumGroup> albums) async {
    switch (command) {
      case MusicCommand.search:
        toggleSearch();
      case MusicCommand.select:
        selection.begin();
      case MusicCommand.add:
        final repository = context.read<LibraryController>().repository;
        if (repository == null) return;
        final ids = <int>[];
        for (final album in albums) {
          if (!selection.isSelected(_albumKey(album))) continue;
          final rows = await repository.tracksForAlbum(
            album: album.album,
            artist: album.artist,
          );
          ids.addAll([for (final track in rows) track.id]);
        }
        if (!mounted) return;
        await showAddToPlaylist(context, ids);
        if (mounted) selection.exit();
      case MusicCommand.remove:
      case MusicCommand.reorder:
      case MusicCommand.create:
        break;
    }
  }
}

class ArtistListScreen extends StatefulWidget {
  const ArtistListScreen({super.key});

  @override
  State<ArtistListScreen> createState() => _ArtistListScreenState();
}

class _ArtistListScreenState extends State<ArtistListScreen>
    with MusicSection<ArtistListScreen> {
  List<MusicArtistGroup> _artists = const [];
  Set<String> _matchedArtists = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final artists = await repository.artistGroups();
    artists.sort(compareArtists);
    if (!mounted) return;
    setState(() => _artists = artists);
  }

  Future<void> _pull() async {
    try {
      await context.read<LibraryController>().refreshKind(LibraryKind.music);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    await _load();
  }

  List<MusicArtistGroup> get _visible {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return _artists;
    return [
      for (final artist in _artists)
        if (artist.artist.toLowerCase().contains(needle) ||
            _matchedArtists.contains(artist.artist.toLowerCase()))
          artist,
    ];
  }

  Future<void> _collectMatches(String value) async {
    final needle = value.trim();
    if (needle.isEmpty) {
      if (_matchedArtists.isNotEmpty && mounted) {
        setState(() => _matchedArtists = const {});
      }
      return;
    }
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final hits = await repository.searchTracks(needle);
    if (!mounted || query.trim() != needle) return;
    setState(() {
      _matchedArtists = {
        for (final track in hits) track.artist.toLowerCase(),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final artists = _visible;
    return MusicChrome(
      title: loc.musicArtists,
      selecting: selection.active,
      selectedCount: selection.count,
      onExitSelection: selection.exit,
      canPlay: artists.isNotEmpty,
      onPlay: () => unawaited(_play(artists, shuffle: false)),
      onShuffle: () => unawaited(_play(artists, shuffle: true)),
      menu: sectionMenu(
        loc,
        canAdd: true,
        canDelete: false,
        canReorder: false,
        canCreate: false,
      ),
      onMenu: (command) => unawaited(_onMenu(command, artists)),
      searching: searching,
      searchController: searchController,
      onQuery: (value) {
        setState(() => query = value);
        unawaited(_collectMatches(value));
      },
      onRefresh: _pull,
      busy: context.watch<LibraryController>().busy,
      body: ListView(
        children: [
          for (final artist in artists)
            ListTile(
              leading: Icon(
                selection.isSelected(artist.artist)
                    ? Icons.check_circle
                    : Icons.person_outline,
              ),
              title: Text(artist.artist),
              subtitle: Text(loc.musicTrackCount(artist.trackCount)),
              selected: selection.isSelected(artist.artist),
              onTap: () {
                if (selection.active) {
                  selection.toggle(artist.artist);
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ArtistDetailScreen(artist: artist.artist),
                  ),
                );
              },
              onLongPress: () => selection.enter(artist.artist),
            ),
        ],
      ),
    );
  }

  Future<void> _play(
    List<MusicArtistGroup> artists, {
    required bool shuffle,
  }) async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final tracks = <MusicTrack>[];
    for (final artist in artists) {
      tracks.addAll(await repository.tracksByArtist(artist.artist));
    }
    if (!mounted) return;
    await startQueue(
      context,
      tracks: tracks,
      origin: artists.length == 1
          ? ArtistOrigin(artists.first.artist)
          : const ArtistsOrigin(),
      shuffle: shuffle,
    );
  }

  Future<void> _onMenu(
    MusicCommand command,
    List<MusicArtistGroup> artists,
  ) async {
    switch (command) {
      case MusicCommand.search:
        toggleSearch();
      case MusicCommand.select:
        selection.begin();
      case MusicCommand.add:
        final repository = context.read<LibraryController>().repository;
        if (repository == null) return;
        final ids = <int>[];
        for (final artist in artists) {
          if (!selection.isSelected(artist.artist)) continue;
          final rows = await repository.tracksByArtist(artist.artist);
          ids.addAll([for (final track in rows) track.id]);
        }
        if (!mounted) return;
        await showAddToPlaylist(context, ids);
        if (mounted) selection.exit();
      case MusicCommand.remove:
      case MusicCommand.reorder:
      case MusicCommand.create:
        break;
    }
  }
}

class ArtistDetailScreen extends StatefulWidget {
  const ArtistDetailScreen({super.key, required this.artist});

  final String artist;

  @override
  State<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends State<ArtistDetailScreen>
    with MusicSection<ArtistDetailScreen> {
  List<MusicTrack> _tracks = const [];
  List<MusicAlbumGroup> _albums = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final tracks = await repository.tracksByArtist(widget.artist);
    final albums = await repository.albumGroups(artist: widget.artist);
    albums.sort(compareAlbumGroups);
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _albums = albums;
    });
  }

  Future<void> _pull() async {
    try {
      await context.read<LibraryController>().refreshKind(LibraryKind.music);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    final origin = ArtistOrigin(widget.artist);
    final tracks = filterTracks(_tracks, query);
    final needle = query.trim().toLowerCase();
    final matchedAlbums = {for (final track in tracks) track.album};
    final albums = [
      for (final album in _albums)
        if (needle.isEmpty ||
            album.album.toLowerCase().contains(needle) ||
            matchedAlbums.contains(album.album))
          album,
    ];
    return MusicChrome(
      title: widget.artist,
      selecting: selection.active,
      selectedCount: selection.count,
      onExitSelection: selection.exit,
      canPlay: tracks.isNotEmpty,
      onPlay: () =>
          unawaited(startQueue(context, tracks: tracks, origin: origin)),
      onShuffle: () => unawaited(
        startQueue(context, tracks: tracks, origin: origin, shuffle: true),
      ),
      menu: sectionMenu(
        loc,
        canAdd: true,
        canDelete: false,
        canReorder: false,
        canCreate: false,
      ),
      onMenu: (command) => unawaited(_onMenu(command, albums)),
      searching: searching,
      searchController: searchController,
      onQuery: (value) => setState(() => query = value),
      onRefresh: _pull,
      busy: context.watch<LibraryController>().busy,
      body: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: Text(loc.musicAllSongs),
            subtitle: Text(loc.musicTrackCount(tracks.length)),
            onTap: () {
              if (selection.active) return;
              final shown = tracks;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TrackSectionScreen(
                    title: loc.musicAllSongs,
                    origin: origin,
                    load: (repository) async {
                      if (needle.isEmpty) {
                        return repository.tracksByArtist(widget.artist);
                      }
                      return shown;
                    },
                  ),
                ),
              );
            },
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: albums.length,
            itemBuilder: (context, index) {
              final album = albums[index];
              final key = '${album.artist}\u0000${album.album}';
              final selected = selection.isSelected(key);
              return InkWell(
                onTap: () {
                  if (selection.active) {
                    selection.toggle(key);
                    return;
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AlbumTracksScreen(
                        album: album.album,
                        artist: album.artist,
                      ),
                    ),
                  );
                },
                onLongPress: () => selection.enter(key),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CoverArt(
                            art: album.albumArt,
                            headers: headers,
                            cacheKey: _albumCoverKey(album),
                          ),
                          if (selected)
                            const ColoredBox(
                              color: Color(0x66000000),
                              child:
                                  Icon(Icons.check_circle, color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                    Text(album.album,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      album.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _onMenu(
      MusicCommand command, List<MusicAlbumGroup> albums) async {
    switch (command) {
      case MusicCommand.search:
        toggleSearch();
      case MusicCommand.select:
        selection.begin();
      case MusicCommand.add:
        final repository = context.read<LibraryController>().repository;
        if (repository == null) return;
        final ids = <int>[];
        for (final album in albums) {
          final key = '${album.artist}\u0000${album.album}';
          if (!selection.isSelected(key)) continue;
          final rows = await repository.tracksForAlbum(
            album: album.album,
            artist: album.artist,
          );
          ids.addAll([for (final track in rows) track.id]);
        }
        if (!mounted) return;
        await showAddToPlaylist(context, ids);
        if (mounted) selection.exit();
      case MusicCommand.remove:
      case MusicCommand.reorder:
      case MusicCommand.create:
        break;
    }
  }
}
