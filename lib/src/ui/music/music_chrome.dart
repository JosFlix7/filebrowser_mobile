import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../library/library_models.dart';
import '../../playback/playback_rules.dart';
import '../cover_art.dart';
import '../preview_cache.dart';
import '../selection_controller.dart';

enum MusicCommand { search, select, add, remove, reorder, create }

mixin MusicSection<T extends StatefulWidget> on State<T> {
  final SelectionController selection = SelectionController();
  final TextEditingController searchController = TextEditingController();
  bool searching = false;
  bool reorder = false;
  String query = '';

  @override
  void initState() {
    super.initState();
    selection.addListener(_onSelection);
  }

  void _onSelection() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    selection.removeListener(_onSelection);
    selection.dispose();
    searchController.dispose();
    super.dispose();
  }

  void toggleSearch() {
    setState(() {
      searching = !searching;
      if (!searching) {
        query = '';
        searchController.clear();
      }
    });
  }

  List<PopupMenuEntry<MusicCommand>> sectionMenu(
    AppLocalizations loc, {
    required bool canAdd,
    required bool canDelete,
    required bool canReorder,
    required bool canCreate,
    bool canSelect = true,
  }) {
    if (selection.active) {
      return [
        if (canAdd && selection.count > 0)
          _entry(MusicCommand.add, loc.musicAddToPlaylist, Icons.playlist_add),
        if (canDelete && selection.count > 0)
          _entry(MusicCommand.remove, loc.actionDelete, Icons.delete_outline),
      ];
    }
    return [
      _entry(MusicCommand.search, loc.browserSearchTooltip, Icons.search),
      if (canSelect)
        _entry(MusicCommand.select, loc.musicSelect, Icons.checklist),
      if (canReorder)
        _entry(
          MusicCommand.reorder,
          reorder ? loc.musicReorderDone : loc.musicReorder,
          Icons.swap_vert,
        ),
      if (canCreate)
        _entry(MusicCommand.create, loc.musicNewPlaylist, Icons.add),
    ];
  }

  PopupMenuEntry<MusicCommand> _entry(
    MusicCommand command,
    String label,
    IconData icon,
  ) {
    return PopupMenuItem(
      value: command,
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Text(label),
        ],
      ),
    );
  }
}

class MusicChrome extends StatelessWidget {
  const MusicChrome({
    super.key,
    required this.title,
    required this.selecting,
    required this.selectedCount,
    required this.onExitSelection,
    required this.canPlay,
    required this.onPlay,
    required this.onShuffle,
    required this.menu,
    required this.onMenu,
    required this.searching,
    required this.searchController,
    required this.onQuery,
    required this.body,
    this.onRefresh,
    this.busy = false,
  });

  final String title;
  final bool selecting;
  final int selectedCount;
  final VoidCallback onExitSelection;
  final bool canPlay;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;
  final List<PopupMenuEntry<MusicCommand>> menu;
  final void Function(MusicCommand command) onMenu;
  final bool searching;
  final TextEditingController searchController;
  final ValueChanged<String> onQuery;
  final Widget body;
  final Future<void> Function()? onRefresh;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final scroll = onRefresh == null
        ? body
        : RefreshIndicator(onRefresh: onRefresh!, child: body);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          selecting ? loc.browserSelectedCount(selectedCount) : title,
        ),
        leading: selecting
            ? IconButton(
                tooltip: loc.browserExitSelectionTooltip,
                onPressed: onExitSelection,
                icon: const Icon(Icons.close),
              )
            : null,
        bottom: busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: canPlay ? onPlay : null,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(
                    loc.musicPlayInOrder,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: canPlay ? onShuffle : null,
                  icon: const Icon(Icons.shuffle),
                  label: Text(
                    loc.musicPlayShuffled,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              PopupMenuButton<MusicCommand>(
                tooltip: loc.browserMoreOptionsTooltip,
                onSelected: onMenu,
                itemBuilder: (_) => menu,
              ),
            ],
          ),
          if (searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: searchController,
                decoration: InputDecoration(
                  hintText: loc.musicSearchHint,
                  suffixIcon: IconButton(
                    tooltip: loc.searchClearTooltip,
                    onPressed: () {
                      searchController.clear();
                      onQuery('');
                    },
                    icon: const Icon(Icons.clear),
                  ),
                ),
                onChanged: onQuery,
              ),
            ),
          Expanded(child: scroll),
        ],
      ),
    );
  }
}

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    this.artHeaders = const {},
    this.showPlayCount = false,
  });

  final MusicTrack track;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final Map<String, String> artHeaders;

  /// Most played only. Other lists leave this false so the row stays unchanged.
  final bool showPlayCount;

  @override
  Widget build(BuildContext context) {
    final seconds = track.durationSeconds;
    final meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (track.favorite) const Icon(Icons.favorite, size: 16),
        if (seconds != null && seconds > 0) ...[
          const SizedBox(width: 8),
          Text(formatPlaybackClock(Duration(seconds: seconds))),
        ],
      ],
    );
    return ListTile(
      selected: selected,
      leading: SizedBox(
        width: 48,
        height: 48,
        child: CoverArt(
          art: track.albumArt,
          headers: artHeaders,
          cacheKey: networkCoverCacheKey(
            art: track.albumArt,
            source: track.source,
            path: track.path,
            size: track.size,
            modified: track.modified,
          ),
        ),
      ),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${track.artist} · ${track.album}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: showPlayCount
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                meta,
                Text(
                  AppLocalizations.of(context).musicPlayCount(track.playCount),
                ),
              ],
            )
          : meta,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
