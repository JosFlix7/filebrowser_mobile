import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../library/library.dart';
import '../../playback/playback_controller.dart';
import '../../playback/queue_origin.dart';
import '../error_display.dart';
import '../library_controller.dart';

Future<void> startQueue(
  BuildContext context, {
  required List<MusicTrack> tracks,
  required QueueOrigin origin,
  int startIndex = 0,
  bool shuffle = false,
}) async {
  if (tracks.isEmpty) return;
  final playback = context.read<PlaybackController>();
  final messenger = ScaffoldMessenger.of(context);
  final loc = AppLocalizations.of(context);
  try {
    await playback.playTracks(
      tracks,
      origin: origin,
      startIndex: startIndex,
      shuffle: shuffle,
    );
  } catch (error) {
    if (!context.mounted) return;
    showErrorSnackBar(messenger, loc.playbackCouldNotStart('$error'));
  }
}

Future<void> showAddToPlaylist(
  BuildContext context,
  List<int> trackIds,
) async {
  if (trackIds.isEmpty) return;
  final repository = context.read<LibraryController>().repository;
  if (repository == null) return;
  final playlists = await repository.listPlaylists();
  if (!context.mounted) return;
  final loc = AppLocalizations.of(context);
  final choice = await showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(
        children: [
          ListTile(title: Text(loc.musicAddToPlaylist)),
          for (final playlist in playlists)
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: Text(playlist.name),
              onTap: () => Navigator.pop(ctx, playlist.id),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: Text(loc.musicNewPlaylist),
            onTap: () => Navigator.pop(ctx, -1),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  var playlistId = choice;
  if (choice == -1) {
    final created = await promptNewPlaylist(context);
    if (created == null || !context.mounted) return;
    playlistId = created.id;
  }
  final current = context.read<LibraryController>().repository;
  if (current == null) return;
  for (final id in trackIds) {
    await current.addPlaylistEntry(playlistId, id);
  }
}

Future<Playlist?> promptNewPlaylist(BuildContext context) async {
  final loc = AppLocalizations.of(context);
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(loc.musicNewPlaylist),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: loc.musicPlaylistName),
        onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(loc.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: Text(loc.actionCreate),
        ),
      ],
    ),
  );
  if (name == null || name.isEmpty || !context.mounted) return null;
  return context.read<LibraryController>().repository?.createPlaylist(name);
}
