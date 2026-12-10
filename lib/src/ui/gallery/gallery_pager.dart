import 'dart:async';

import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

import '../../../l10n/app_localizations.dart';
import '../../api/filebrowser_client.dart';
import '../../library/library.dart';
import '../file_details_sheet.dart';
import '../image_gallery_screen.dart';
import '../item_actions.dart';
import '../library_controller.dart';
import '../media_resources.dart';
import '../video_player_screen.dart';

/// Swipes through one album. Photos use [serverPreviewPage]; videos use
/// [VideoPlayerScreen] on the raw download URL (no `inline=true`).
class GalleryPager extends StatefulWidget {
  const GalleryPager({
    super.key,
    required this.client,
    required this.items,
    required this.initialIndex,
  });

  final FileBrowserClient client;
  final List<GalleryItem> items;
  final int initialIndex;

  @override
  State<GalleryPager> createState() => _GalleryPagerState();
}

class _GalleryPagerState extends State<GalleryPager> {
  late final PageController _pageController;
  late List<GalleryItem> _items;
  late int _index;
  var _changed = false;
  var _leaving = false;

  @override
  void initState() {
    super.initState();
    _items = [...widget.items];
    _index = widget.initialIndex.clamp(0, _items.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _leave() {
    if (_leaving) return;
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(_changed);
    });
  }

  Future<void> _rename(ItemActions actions) async {
    final item = _items[_index];
    final renamed = await withClientSource(
      widget.client,
      item.source,
      () => actions.rename(context, resourceFromGalleryItem(item)),
    );
    if (renamed) _changed = true;
    if (renamed && mounted) _leave();
  }

  Future<void> _delete(ItemActions actions) async {
    final item = _items[_index];
    final deleted = await withClientSource(
      widget.client,
      item.source,
      () => actions.delete(context, resourceFromGalleryItem(item)),
    );
    if (!deleted || !mounted) return;
    _changed = true;
    if (_items.length <= 1) {
      _leave();
      return;
    }
    setState(() {
      _items.removeAt(_index);
      if (_index >= _items.length) _index = _items.length - 1;
    });
    _pageController.jumpToPage(_index);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final current = _items[_index];
    final actions = ItemActions.of(context);
    return PopScope(
      canPop: _leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            loc.galleryTitle(_index + 1, _items.length, current.name),
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.info_outline),
              tooltip: loc.actionDetails,
              onPressed: () => FileDetailsSheet.show(
                context,
                resource: resourceFromGalleryItem(current),
                client: detachedFileBrowserClient(
                  widget.client,
                  source: current.source,
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: loc.browserMoreOptionsTooltip,
              onSelected: (choice) {
                switch (choice) {
                  case 'share':
                    unawaited(
                      withClientSource(
                        widget.client,
                        current.source,
                        () => actions.showShareChooser(context, [
                          resourceFromGalleryItem(current),
                        ]),
                      ),
                    );
                  case 'download':
                    unawaited(
                      withClientSource(
                        widget.client,
                        current.source,
                        () => actions.download(
                          context,
                          resourceFromGalleryItem(current),
                        ),
                      ),
                    );
                  case 'rename':
                    unawaited(_rename(actions));
                  case 'delete':
                    unawaited(_delete(actions));
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'share', child: Text(loc.actionShare)),
                PopupMenuItem(
                    value: 'download', child: Text(loc.actionDownload)),
                if (actions.canModify) ...[
                  PopupMenuItem(value: 'rename', child: Text(loc.actionRename)),
                  PopupMenuItem(value: 'delete', child: Text(loc.actionDelete)),
                ],
              ],
            ),
          ],
        ),
        body: PhotoViewGallery.builder(
          pageController: _pageController,
          itemCount: _items.length,
          backgroundDecoration: const BoxDecoration(color: Colors.black),
          onPageChanged: (index) => setState(() => _index = index),
          builder: (context, index) {
            final item = _items[index];
            if (item.kind == GalleryMediaKind.video) {
              return PhotoViewGalleryPageOptions.customChild(
                child: VideoPlayerScreen(
                  embedded: true,
                  active: index == _index,
                  url: widget.client.rawUri(item.path, source: item.source),
                  headers: widget.client.authHeaders,
                  title: item.name,
                ),
                // The page is already the viewer. A full-screen childSize is
                // scaled down to fit under the app bar and shrinks the video.
                disableGestures: true,
                initialScale: PhotoViewComputedScale.contained,
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.contained,
              );
            }
            return serverPreviewPage(
              client: widget.client,
              path: item.path,
              source: item.source,
              size: item.size,
              modified: item.modified,
            );
          },
        ),
      ),
    );
  }
}
