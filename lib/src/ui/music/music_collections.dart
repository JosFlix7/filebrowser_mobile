import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../library/library.dart';
import '../../playback/playback_rules.dart';
import '../../playback/queue_origin.dart';
import '../library_controller.dart';
import 'music_actions.dart';
import 'music_chrome.dart';

class PlaylistListScreen extends StatefulWidget {
  const PlaylistListScreen({super.key});

  @override
  State<PlaylistListScreen> createState() => _PlaylistListScreenState();
}

class _PlaylistListScreenState extends State<PlaylistListScreen>
    with MusicSection<PlaylistListScreen> {
  List<Playlist> _playlists = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final playlists = await repository.listPlaylists();
    if (!mounted) return;
    setState(() => _playlists = playlists);
  }

  List<Playlist> get _visible {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return _playlists;
    return [
      for (final playlist in _playlists)
        if (playlist.name.toLowerCase().contains(needle)) playlist,
    ];
  }

  String _key(Playlist playlist) => 'playlist:${playlist.id}';

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final playlists = _visible;
    return PopScope(
      canPop: !selection.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) selection.exit();
      },
      child: MusicChrome(
        title: loc.musicPlaylists,
        selecting: selection.active,
        selectedCount: selection.count,
        onExitSelection: selection.exit,
        canPlay: playlists.isNotEmpty,
        onPlay: () => unawaited(_play(playlists, shuffle: false)),
        onShuffle: () => unawaited(_play(playlists, shuffle: true)),
        menu: sectionMenu(
          loc,
          canAdd: false,
          canDelete: true,
          canReorder: false,
          canCreate: true,
        ),
        onMenu: (command) => unawaited(_onMenu(command, playlists)),
        searching: searching,
        searchController: searchController,
        onQuery: (value) => setState(() => query = value),
        body: ListView(
          children: [
            for (final playlist in playlists)
              ListTile(
                selected: selection.isSelected(_key(playlist)),
                leading: const Icon(Icons.queue_music),
                title: Text(playlist.name),
                onTap: () {
                  if (selection.active) {
                    selection.toggle(_key(playlist));
                    return;
                  }
                  unawaited(
                    Navigator.of(context)
                        .push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PlaylistTracksScreen(playlist: playlist),
                          ),
                        )
                        .then((_) {
                      if (mounted) unawaited(_load());
                    }),
                  );
                },
                onLongPress: () => selection.enter(_key(playlist)),
              ),
            if (playlists.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: Text(loc.musicNoSongs)),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _play(List<Playlist> playlists, {required bool shuffle}) async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final tracks = <MusicTrack>[];
    for (final playlist in playlists) {
      final rows = await repository.playlistTracks(playlist.id);
      tracks.addAll([for (final row in rows) row.track]);
    }
    if (!mounted) return;
    await startQueue(
      context,
      tracks: tracks,
      origin: playlists.length == 1
          ? PlaylistOrigin(id: playlists.first.id, name: playlists.first.name)
          : const PlaylistsOrigin(),
      shuffle: shuffle,
    );
  }

  Future<void> _onMenu(MusicCommand command, List<Playlist> playlists) async {
    switch (command) {
      case MusicCommand.search:
        toggleSearch();
      case MusicCommand.select:
        selection.begin();
      case MusicCommand.create:
        final created = await promptNewPlaylist(context);
        if (created != null) await _load();
      case MusicCommand.remove:
        await _delete(playlists);
      case MusicCommand.add:
      case MusicCommand.reorder:
        break;
    }
  }

  Future<void> _delete(List<Playlist> playlists) async {
    final loc = AppLocalizations.of(context);
    final picked = [
      for (final playlist in playlists)
        if (selection.isSelected(_key(playlist))) playlist,
    ];
    if (picked.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.musicDeletePlaylistsTitle(picked.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(loc.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(loc.actionDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    for (final playlist in picked) {
      await repository.deletePlaylist(playlist.id);
    }
    selection.exit();
    await _load();
  }
}

class PlaylistTracksScreen extends StatefulWidget {
  const PlaylistTracksScreen({super.key, required this.playlist});

  final Playlist playlist;

  @override
  State<PlaylistTracksScreen> createState() => _PlaylistTracksScreenState();
}

class _PlaylistTracksScreenState extends State<PlaylistTracksScreen>
    with MusicSection<PlaylistTracksScreen> {
  List<PlaylistTrack> _rows = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final rows = await repository.playlistTracks(widget.playlist.id);
    if (!mounted) return;
    setState(() => _rows = rows);
  }

  List<PlaylistTrack> get _visible => [
        for (final row in _rows)
          if (trackMatches(row.track, query)) row,
      ];

  String _key(PlaylistTrack row) => 'entry:${row.entry.id}';

  QueueOrigin get _origin => PlaylistOrigin(
        id: widget.playlist.id,
        name: widget.playlist.name,
      );

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final rows = reorder ? _rows : _visible;
    final tracks = [for (final row in rows) row.track];
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    return PopScope(
      canPop: !selection.active && !reorder,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selection.active) {
          selection.exit();
          return;
        }
        setState(() => reorder = false);
      },
      child: MusicChrome(
        title: widget.playlist.name,
        selecting: selection.active,
        selectedCount: selection.count,
        onExitSelection: selection.exit,
        canPlay: tracks.isNotEmpty && !reorder,
        onPlay: () => unawaited(startQueue(context, tracks: tracks, origin: _origin)),
        onShuffle: () => unawaited(
          startQueue(context, tracks: tracks, origin: _origin, shuffle: true),
        ),
        menu: sectionMenu(
          loc,
          canAdd: true,
          canDelete: true,
          canReorder: true,
          canCreate: false,
        ),
        onMenu: (command) => unawaited(_onMenu(command, rows)),
        searching: searching,
        searchController: searchController,
        onQuery: (value) => setState(() => query = value),
        body: reorder ? _reorderList(headers) : _list(rows, headers),
      ),
    );
  }

  Widget _list(List<PlaylistTrack> rows, Map<String, String> headers) {
    if (rows.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 80),
          Center(child: Text(AppLocalizations.of(context).musicNoSongs)),
        ],
      );
    }
    final tracks = [for (final row in rows) row.track];
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        return TrackTile(
          track: row.track,
          artHeaders: headers,
          selected: selection.isSelected(_key(row)),
          onTap: () {
            if (selection.active) {
              selection.toggle(_key(row));
            } else {
              unawaited(
                startQueue(
                  context,
                  tracks: tracks,
                  origin: _origin,
                  startIndex: index,
                ),
              );
            }
          },
          onLongPress: () => selection.enter(_key(row)),
        );
      },
    );
  }

  Widget _reorderList(Map<String, String> headers) {
    return ReorderableListView.builder(
      itemCount: _rows.length,
      onReorderItem: (oldIndex, newIndex) =>
          unawaited(_reorder(oldIndex, newIndex)),
      itemBuilder: (context, index) {
        final row = _rows[index];
        return TrackTile(
          key: ValueKey(row.entry.id),
          track: row.track,
          artHeaders: headers,
          selected: false,
          onTap: () {},
          onLongPress: () {},
        );
      },
    );
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    await repository.reorderPlaylist(widget.playlist.id, oldIndex, newIndex);
    await _load();
  }

  Future<void> _onMenu(MusicCommand command, List<PlaylistTrack> rows) async {
    switch (command) {
      case MusicCommand.search:
        if (reorder) return;
        toggleSearch();
      case MusicCommand.select:
        setState(() => reorder = false);
        selection.begin();
      case MusicCommand.reorder:
        setState(() {
          reorder = !reorder;
          searching = false;
          query = '';
          searchController.clear();
        });
        selection.exit();
      case MusicCommand.add:
        await showAddToPlaylist(context, [
          for (final row in rows)
            if (selection.isSelected(_key(row))) row.track.id,
        ]);
        if (mounted) selection.exit();
      case MusicCommand.remove:
        await _remove(rows);
      case MusicCommand.create:
        break;
    }
  }

  Future<void> _remove(List<PlaylistTrack> rows) async {
    final loc = AppLocalizations.of(context);
    final picked = [
      for (final row in rows)
        if (selection.isSelected(_key(row))) row,
    ];
    if (picked.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.musicRemoveFromPlaylistTitle(picked.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(loc.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(loc.actionDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    for (final row in picked) {
      await repository.removePlaylistEntry(row.entry.id);
    }
    selection.exit();
    await _load();
  }
}

class MusicSearchScreen extends StatefulWidget {
  const MusicSearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  State<MusicSearchScreen> createState() => _MusicSearchScreenState();
}

class _MusicSearchScreenState extends State<MusicSearchScreen> {
  late final TextEditingController _controller;
  List<MusicTrack> _tracks = const [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    unawaited(_search(widget.initialQuery));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return;
    final tracks = await repository.searchTracks(query);
    if (!mounted) return;
    setState(() => _tracks = tracks);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final headers =
        context.watch<AuthController>().client?.authHeaders ?? const {};
    final origin = SearchOrigin(_controller.text);
    return Scaffold(
      appBar: AppBar(title: Text(loc.musicGlobalSearch)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(hintText: loc.musicSearchHint),
              onChanged: (value) => unawaited(_search(value)),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: _tracks.isEmpty
                      ? null
                      : () => unawaited(
                            startQueue(context, tracks: _tracks, origin: origin),
                          ),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(loc.musicPlayInOrder),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: _tracks.isEmpty
                      ? null
                      : () => unawaited(
                            startQueue(
                              context,
                              tracks: _tracks,
                              origin: origin,
                              shuffle: true,
                            ),
                          ),
                  icon: const Icon(Icons.shuffle),
                  label: Text(loc.musicPlayShuffled),
                ),
              ),
            ],
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _tracks.length,
              itemBuilder: (context, index) {
                final track = _tracks[index];
                return TrackTile(
                  track: track,
                  artHeaders: headers,
                  selected: false,
                  onTap: () => unawaited(
                    startQueue(
                      context,
                      tracks: _tracks,
                      origin: SearchOrigin(_controller.text),
                      startIndex: index,
                    ),
                  ),
                  onLongPress: () {},
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
