import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:chewie/src/notifiers/player_notifier.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../l10n/app_localizations.dart';
import '../api/filebrowser_client.dart';
import '../api/models.dart';
import 'error_display.dart';
import 'file_details_sheet.dart';
import 'item_actions.dart';

/// Fills the gallery viewer. Tests measure this box against the page.
const Key embeddedVideoSurfaceKey = Key('embedded-video-surface');

/// Streams a video from the server download endpoint (no `inline=true`; Quantum
/// 2.0 answers that with 403 for media) with native controls. Auth is passed
/// via the `Authorization: Bearer` HTTP header.
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.url,
    required this.headers,
    required this.title,
    this.resource,
    this.client,
    this.actions,
    this.onChanged,
    this.embedded = false,
    this.active = true,
  });

  final Uri url;
  final Map<String, String> headers;
  final String title;

  /// The file behind this stream; when supplied (together with [client]) an
  /// "Info" action exposes its [FileDetailsSheet].
  final FbResource? resource;
  final FileBrowserClient? client;

  /// The shared per-item flows; when supplied (together with [resource]) the
  /// app bar carries the full [ItemActionsMenu].
  final ItemActions? actions;

  /// Invoked after a rename/delete here changed the server, so the screen
  /// beneath (the browser) can refresh its listing.
  final VoidCallback? onChanged;

  /// Album pager hosts the player without a second app bar.
  final bool embedded;

  /// Inactive pager pages stay dark and do not open a stream.
  final bool active;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  String? _error;
  var _opening = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) unawaited(_init());
  }

  @override
  void didUpdateWidget(covariant VideoPlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      unawaited(_init());
    } else if (!widget.active && oldWidget.active) {
      _release();
    }
  }

  Future<void> _init() async {
    if (_opening || _video != null || !widget.active) return;
    _opening = true;
    var retry = false;
    try {
      final video =
          VideoPlayerController.networkUrl(widget.url, httpHeaders: widget.headers);
      await video.initialize();
      if (!mounted || !widget.active) {
        await video.dispose();
        retry = mounted && widget.active;
        return;
      }
      setState(() {
        _video = video;
        _chewie = ChewieController(
          videoPlayerController: video,
          autoPlay: true,
          looping: false,
          aspectRatio: video.value.aspectRatio,
          allowFullScreen: !widget.embedded,
        );
      });
    } catch (e) {
      if (mounted && widget.active) setState(() => _error = e.toString());
    } finally {
      _opening = false;
      if (retry) unawaited(_init());
    }
  }

  void _release() {
    _chewie?.dispose();
    _video?.dispose();
    _chewie = null;
    _video = null;
    _error = null;
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  /// The playing file was renamed or deleted: the stream URL is now stale, so
  /// notify the browser and close. Invoked after an async flow, hence the
  /// mounted guard.
  void _closeAfterChange() {
    widget.onChanged?.call();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    if (widget.embedded) {
      return SizedBox.expand(
        key: embeddedVideoSurfaceKey,
        child: ColoredBox(
          color: Colors.black,
          child: _embeddedBody(loc),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.resource != null && widget.client != null)
            IconButton(
              icon: const Icon(Icons.info_outline),
              tooltip: loc.actionDetails,
              onPressed: () => FileDetailsSheet.show(
                context,
                resource: widget.resource!,
                client: widget.client!,
              ),
            ),
          if (widget.resource != null && widget.actions != null)
            ItemActionsMenu(
              actions: widget.actions!,
              resource: widget.resource!,
              onRenamed: _closeAfterChange,
              onDeleted: _closeAfterChange,
            ),
        ],
      ),
      body: Center(child: _body(loc)),
    );
  }

  /// Gallery pages have an app bar, so they are shorter than [MediaQuery.size].
  /// Chewie sizes itself from that full-screen ratio and then looks inset.
  /// This stack uses the viewer's own constraints instead.
  Widget _embeddedBody(AppLocalizations loc) {
    if (!widget.active) {
      return const Center(
        child: Icon(Icons.play_circle_fill, color: Colors.white, size: 64),
      );
    }
    if (_error != null) return Center(child: _errorBody(loc));
    final chewie = _chewie;
    final video = _video;
    if (chewie == null || video == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _FullBleedVideo(controller: chewie, video: video);
  }

  Widget _body(AppLocalizations loc) {
    if (_error != null) return _errorBody(loc);
    final chewie = _chewie;
    if (chewie != null) return Chewie(controller: chewie);
    return const CircularProgressIndicator();
  }

  Widget _errorBody(AppLocalizations loc) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            loc.videoCouldNotPlay(_error!),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => copyErrorToClipboard(
              loc.videoCouldNotPlay(_error!),
              ScaffoldMessenger.of(context),
            ),
            icon: const Icon(Icons.copy, size: 18, color: Colors.white70),
            label: Text(
              loc.actionCopy,
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

/// Video and controls stretched to the parent, with the picture keeping its
/// own aspect ratio inside that rectangle.
class _FullBleedVideo extends StatefulWidget {
  const _FullBleedVideo({required this.controller, required this.video});

  final ChewieController controller;
  final VideoPlayerController video;

  @override
  State<_FullBleedVideo> createState() => _FullBleedVideoState();
}

class _FullBleedVideoState extends State<_FullBleedVideo> {
  late final PlayerNotifier _notifier = PlayerNotifier.init();

  @override
  void dispose() {
    _notifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = widget.video.value.aspectRatio;
    return ChewieControllerProvider(
      controller: widget.controller,
      child: ChangeNotifierProvider<PlayerNotifier>.value(
        value: _notifier,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: ratio == 0 ? 1 : ratio,
                child: VideoPlayer(widget.video),
              ),
            ),
            const MaterialControls(),
          ],
        ),
      ),
    );
  }
}
