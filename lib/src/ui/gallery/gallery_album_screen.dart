import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../data/preferences_store.dart';
import '../../library/library.dart';
import '../batch_ops.dart';
import '../destination_picker.dart';
import '../error_display.dart';
import '../file_details_sheet.dart';
import '../item_actions.dart';
import '../library_controller.dart';
import '../media_resources.dart';
import '../preview_cache.dart';
import '../selection_controller.dart';
import 'gallery_pager.dart';
import 'gallery_sort_button.dart';
import 'gallery_transfer.dart';

class GalleryAlbumScreen extends StatefulWidget {
  const GalleryAlbumScreen({super.key, required this.album});

  final GalleryAlbum album;

  @override
  State<GalleryAlbumScreen> createState() => _GalleryAlbumScreenState();
}

class _GalleryAlbumScreenState extends State<GalleryAlbumScreen> {
  final SelectionController _selection = SelectionController();
  List<GalleryItem>? _items;
  ConflictChoice? _bulkConflict;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_rebuild);
    Zone.root.scheduleMicrotask(() => unawaited(_load()));
  }

  @override
  void dispose() {
    _selection.removeListener(_rebuild);
    _selection.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final repository = context.read<LibraryController>().repository;
    final items = repository == null
        ? const <GalleryItem>[]
        : await repository.albumItems(widget.album.id);
    if (!mounted) return;
    setState(() => _items = items);
  }

  Future<void> _reload() async {
    _selection.exit();
    await _load();
  }

  Future<void> _toggleOrder() async {
    final prefs = context.read<PreferencesStore>();
    await prefs.setGalleryNewestFirst(!prefs.galleryNewestFirst);
    if (mounted) setState(() {});
  }

  Future<void> _refreshIndex() async {
    final library = context.read<LibraryController>();
    try {
      await library.refreshKind(LibraryKind.gallery);
    } catch (error) {
      if (!mounted) return;
      showErrorSnackBar(ScaffoldMessenger.of(context), '$error');
    }
    if (mounted) await _reload();
  }

  List<GalleryItem> _selected(List<GalleryItem> items) {
    return [
      for (final item in items)
        if (_selection.isSelected(item.path)) item,
    ];
  }

  Future<void> _moveOrCopy(List<GalleryItem> items, TransferOp op) async {
    final picked = _selected(items);
    if (picked.isEmpty) return;
    final loc = AppLocalizations.of(context);
    final where = await askGalleryDestination(context);
    if (where == null || !mounted) return;
    final browser = context.read<AuthController>().client;
    if (browser == null) return;
    final fork =
        detachedFileBrowserClient(browser, source: picked.first.source);
    final String? dest;
    if (where == GalleryDestination.album) {
      dest = await _pickAlbum(picked.first.source);
    } else {
      dest = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => DestinationPicker(
            client: fork,
            title:
                op == TransferOp.move ? loc.browserMoveTo : loc.browserCopyTo,
            confirmLabel: op == TransferOp.move
                ? loc.browserMoveHere
                : loc.browserCopyHere,
            initialPath: widget.album.path,
            canCreate: context.read<AuthController>().user?.canCreate ?? false,
          ),
        ),
      );
    }
    if (dest == null || !mounted) return;
    _bulkConflict = null;
    final messenger = ScaffoldMessenger.of(context);
    final result = await runTransferBatch(
      client: fork,
      op: op,
      items: [for (final item in picked) resourceFromGalleryItem(item)],
      destDir: dest,
      onConflict: (item, _) => askTransferConflict(
        context,
        item,
        remembered: _bulkConflict,
        remember: (choice) => _bulkConflict = choice,
      ),
      moveIntoSelfError: loc.batchMoveIntoSelfError,
    );
    if (!mounted) return;
    showBatchSummary(messenger, loc, op, result);
    await _refreshIndex();
  }

  Future<String?> _pickAlbum(String source) async {
    final loc = AppLocalizations.of(context);
    final repository = context.read<LibraryController>().repository;
    if (repository == null) return null;
    final albums = await repository.listAlbums(source: source);
    if (!mounted) return null;
    final others = [
      for (final album in albums)
        if (album.path != widget.album.path) album,
    ];
    if (others.isEmpty) {
      showErrorSnackBar(
        ScaffoldMessenger.of(context),
        loc.galleryNoOtherAlbums,
      );
      return null;
    }
    return showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          children: [
            ListTile(title: Text(loc.galleryPickAlbum)),
            for (final album in others)
              ListTile(
                leading: const Icon(Icons.photo_album_outlined),
                title: Text(album.name),
                subtitle: Text(album.path),
                onTap: () => Navigator.pop(ctx, album.path),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(GalleryItem item) async {
    final client = context.read<AuthController>().client;
    if (client == null) return;
    final renamed = await withClientSource(
      client,
      item.source,
      () => ItemActions.of(context)
          .rename(context, resourceFromGalleryItem(item)),
    );
    if (renamed) await _refreshIndex();
  }

  Future<void> _delete(List<GalleryItem> items) async {
    final picked = _selected(items);
    if (picked.isEmpty) return;
    final loc = AppLocalizations.of(context);
    final client = context.read<AuthController>().client;
    if (client == null) return;
    if (picked.length == 1) {
      final deleted = await withClientSource(
        client,
        picked.first.source,
        () => ItemActions.of(context).delete(
          context,
          resourceFromGalleryItem(picked.first),
        ),
      );
      if (deleted) await _refreshIndex();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.browserDeleteCountTitle(picked.length)),
        content: Text(loc.browserDeleteSelectedWarning),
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
    final fork = detachedFileBrowserClient(client, source: picked.first.source);
    final failures = <String>[];
    for (final item in picked) {
      try {
        await fork.delete(item.path);
      } catch (error) {
        failures.add('${item.name}: $error');
      }
    }
    if (!mounted) return;
    if (failures.isNotEmpty) {
      showErrorSnackBar(
        ScaffoldMessenger.of(context),
        loc.browserDeleteFailedFor(failures.length, failures.join('\n')),
      );
    }
    await _refreshIndex();
  }

  Future<void> _info(GalleryItem item) async {
    final client = context.read<AuthController>().client;
    if (client == null) return;
    await FileDetailsSheet.show(
      context,
      resource: resourceFromGalleryItem(item),
      client: detachedFileBrowserClient(client, source: item.source),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final selecting = _selection.active;
    final canModify = context.watch<AuthController>().user?.canModify ?? false;
    final newestFirst = context.read<PreferencesStore>().galleryNewestFirst;
    final items = _items == null
        ? null
        : sortGalleryItems(_items!, newestFirst: newestFirst);
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _selection.exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            selecting
                ? loc.browserSelectedCount(_selection.count)
                : widget.album.name,
          ),
          leading: selecting
              ? IconButton(
                  tooltip: loc.browserExitSelectionTooltip,
                  onPressed: _selection.exit,
                  icon: const Icon(Icons.close),
                )
              : null,
          actions: [
            if (!selecting)
              GallerySortButton(
                newestFirst: newestFirst,
                onPressed: () => unawaited(_toggleOrder()),
              ),
          ],
        ),
        bottomNavigationBar: selecting ? _bar(loc, canModify) : null,
        body: items == null
            ? const SizedBox.expand()
            : RefreshIndicator(
                onRefresh: _refreshIndex,
                child: items.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: 120),
                          Center(child: Text(loc.browserEmptyFolder)),
                        ],
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(4),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final selected = _selection.isSelected(item.path);
                          return _MediaTile(
                            item: item,
                            selected: selected,
                            onTap: () async {
                              if (_selection.active) {
                                _selection.toggle(item.path);
                                return;
                              }
                              final changed =
                                  await Navigator.of(context).push<bool>(
                                MaterialPageRoute(
                                  builder: (_) => GalleryPager(
                                    client:
                                        context.read<AuthController>().client!,
                                    items: items,
                                    initialIndex: index,
                                  ),
                                ),
                              );
                              if (changed ?? false) await _refreshIndex();
                            },
                            onLongPress: () => _selection.enter(item.path),
                          );
                        },
                      ),
              ),
      ),
    );
  }

  Widget _bar(AppLocalizations loc, bool canModify) {
    return BottomAppBar(
      child: Builder(
        builder: (context) {
          final items = _items ?? const <GalleryItem>[];
          final picked = _selected(items);
          final one = picked.length == 1 ? picked.first : null;
          final has = picked.isNotEmpty;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _action(
                Icons.drive_file_move_outlined,
                loc.actionMove,
                has && canModify
                    ? () => _moveOrCopy(items, TransferOp.move)
                    : null,
              ),
              _action(
                Icons.copy_outlined,
                loc.actionCopy,
                has && canModify
                    ? () => _moveOrCopy(items, TransferOp.copy)
                    : null,
              ),
              _action(
                Icons.drive_file_rename_outline,
                loc.actionRename,
                one != null && canModify ? () => _rename(one) : null,
              ),
              _action(
                Icons.info_outline,
                loc.actionDetails,
                one == null ? null : () => _info(one),
              ),
              _action(
                Icons.delete_outline,
                loc.actionDelete,
                has && canModify ? () => _delete(items) : null,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _action(IconData icon, String label, VoidCallback? onPressed) {
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon),
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final GalleryItem item;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final client = context.watch<AuthController>().client;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (client == null)
            const ColoredBox(color: Colors.black12)
          else
            CachedNetworkImage(
              imageUrl:
                  client.previewUri(item.path, source: item.source).toString(),
              httpHeaders: client.authHeaders,
              cacheManager: previewCache,
              cacheKey: previewCacheKey(
                source: item.source,
                path: item.path,
                size: item.size,
                modified: item.modified,
                previewSize: previewSizeSmall,
              ),
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) =>
                  const Icon(Icons.broken_image_outlined),
            ),
          if (item.kind == GalleryMediaKind.video)
            const Align(
              alignment: Alignment.center,
              child: Icon(Icons.play_circle_fill, color: Colors.white),
            ),
          if (selected) const ColoredBox(color: Color(0x663F51B5)),
          if (selected)
            const Align(
              alignment: Alignment.topRight,
              child: Icon(Icons.check_circle, color: Colors.white),
            ),
        ],
      ),
    );
  }
}
