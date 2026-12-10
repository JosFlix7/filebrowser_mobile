import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/auth_controller.dart';
import '../library/library_models.dart';
import '../ui/library_controller.dart';
import 'playback_rules.dart';
import 'playback_transport.dart';
import 'queue_origin.dart';
import 'queue_snapshot.dart';

/// The queue, the mini player, and the halfway play-count rule.
class PlaybackController extends ChangeNotifier {
  PlaybackController({
    required this.auth,
    required this.library,
    PlaybackTransport? transport,
    this.onListenCounted,
    QueueSnapshotStore? snapshots,
  }) : _injectedSnapshots = snapshots {
    _callbacks.onFavorite = toggleFavorite;
    _callbacks.onNotificationClosed = close;
    _callbacks.onStopped = _handleExternalStop;
    library.addListener(_onLibraryChanged);
    _scheduleRestore();
    if (transport != null) {
      _transport = transport;
      _bind(transport);
      _bound = true;
    }
  }

  final AuthController auth;
  final LibraryController library;

  /// When set, tests observe the halfway rule without a database.
  final Future<void> Function(int trackId)? onListenCounted;

  final QueueSnapshotStore? _injectedSnapshots;
  final PlaybackCallbacks _callbacks = PlaybackCallbacks();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  PlaybackTransport? _transport;
  bool _bound = false;
  bool _disposed = false;
  bool _restoreAttempted = false;
  int _loadGeneration = 0;
  Future<void> _restoreChain = Future<void>.value();
  Future<QueueSnapshotStore>? _snapshotStore;

  /// Completes after the current restore attempt. Tests await this.
  @visibleForTesting
  Future<void> get restoreSettled => _restoreChain;

  List<MusicTrack> _queue = const [];
  QueueOrigin? _origin;
  int _index = 0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  int? _sessionId;
  ListenGate _gate = ListenGate();

  bool get hasQueue => _queue.isNotEmpty;
  List<MusicTrack> get queue => List<MusicTrack>.unmodifiable(_queue);
  QueueOrigin? get origin => _origin;
  int get index => _index;
  bool get playing => _playing;
  Duration get position => _position;
  int? get androidSessionId => _sessionId;

  MusicTrack? get current {
    if (_queue.isEmpty || _index < 0 || _index >= _queue.length) return null;
    return _queue[_index];
  }

  Duration get duration {
    if (_duration > Duration.zero) return _duration;
    final seconds = current?.durationSeconds;
    if (seconds == null || seconds <= 0) return Duration.zero;
    return Duration(seconds: seconds);
  }

  String get queueLabel => formatQueueIndex(_index, _queue.length);

  String get qualityLabel {
    final track = current;
    if (track == null) return '';
    return formatAudioQuality(
      sampleRate: track.sampleRate,
      bitrate: track.bitrate,
      codec: track.codec,
    );
  }

  /// [tracks] is the list on screen. It becomes the whole queue.
  Future<void> playTracks(
    List<MusicTrack> tracks, {
    required QueueOrigin origin,
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    if (tracks.isEmpty) return;
    final generation = ++_loadGeneration;
    final client = auth.client;
    if (client == null) {
      throw StateError('Not signed in');
    }
    try {
      await auth.ensureFreshSession();
    } catch (_) {}
    final fresh = auth.client ?? client;
    final queue = playbackQueue(tracks, shuffle: shuffle);
    final index = shuffle ? 0 : startIndex.clamp(0, queue.length - 1);
    _queue = queue;
    _index = index;
    _origin = origin;
    _gate = ListenGate();
    _position = Duration.zero;
    _duration = _metadataDuration(queue[index]);
    _notify();
    final headers = Map<String, String>.from(fresh.authHeaders);
    final transport = await _ensure();
    try {
      await transport.load(
        clips: [
          for (final track in queue)
            PlaybackClip(
              // Quantum 2.0 rejects inline=true for audio.
              uri: fresh.rawUri(track.path, source: track.source),
              headers: headers,
              track: track,
            ),
        ],
        index: index,
      );
      await transport.play();
      if (generation != _loadGeneration || _disposed) return;
      await _writeSnapshot();
    } catch (error) {
      _queue = const [];
      _origin = null;
      _index = 0;
      _notify();
      throw StateError('$error');
    }
  }

  Future<void> playPause() async {
    final transport = _transport;
    if (transport == null) return;
    if (_playing) {
      await transport.pause();
    } else {
      await transport.play();
    }
  }

  Future<void> skipNext() async {
    await _transport?.skipToNext();
  }

  Future<void> skipPrevious() async {
    await _transport?.skipToPrevious();
  }

  Future<void> seek(Duration position) async {
    final total = duration;
    var target = position.isNegative ? Duration.zero : position;
    if (total > Duration.zero && target > total) target = total;
    _position = target;
    _notify();
    await _transport?.seek(target);
    await _writeSnapshot();
  }

  Future<void> seekBy(Duration delta) => seek(_position + delta);

  Future<void> toggleFavorite() async {
    final track = current;
    final repository = library.repository;
    if (track == null || repository == null) return;
    try {
      await repository.toggleFavorite(track.id);
      final updated = await repository.trackById(track.id);
      if (updated == null || _disposed) return;
      _replace(updated);
      _transport?.updateCurrent(updated);
      _notify();
    } catch (_) {}
  }

  /// Notification X. Pause and dismiss the notification. The queue, the
  /// current track, and the position stay, and the saved snapshot is kept.
  Future<void> close() async {
    if (_disposed || _queue.isEmpty) return;
    try {
      await _transport?.pause();
      await _transport?.hideNotification();
    } catch (_) {}
    if (_disposed) return;
    _playing = false;
    _notify();
    await _writeSnapshot();
  }

  Future<PlaybackTransport> _ensure() async {
    final existing = _transport;
    final transport = existing ?? await JustAudioTransport.attach(_callbacks);
    _transport = transport;
    if (!_bound) {
      _bind(transport);
      _bound = true;
    }
    return transport;
  }

  void _bind(PlaybackTransport transport) {
    _subscriptions
      ..add(transport.positionStream.listen(_onPosition))
      ..add(transport.durationStream.listen((value) {
        _duration = value ?? Duration.zero;
        _notify();
      }))
      ..add(transport.playingStream.listen((value) {
        final wasPlaying = _playing;
        _playing = value;
        _notify();
        if (wasPlaying && !value) unawaited(_writeSnapshot());
      }))
      ..add(transport.indexStream.listen((value) {
        if (value == null || _queue.isEmpty) return;
        final next = value.clamp(0, _queue.length - 1);
        if (next == _index) return;
        _index = next;
        _position = Duration.zero;
        _notify();
        unawaited(_writeSnapshot());
      }))
      ..add(transport.androidSessionIdStream.listen((value) {
        if (value == _sessionId) return;
        _sessionId = value;
        _notify();
      }));
  }

  void _onPosition(Duration position) {
    _position = position;
    final track = current;
    if (track != null &&
        _gate.shouldCount(
          trackId: track.id,
          position: position,
          duration: duration,
        )) {
      unawaited(_count(track.id));
    }
    _notify();
  }

  Future<void> _count(int trackId) async {
    final custom = onListenCounted;
    if (custom != null) {
      await custom(trackId);
      return;
    }
    final repository = library.repository;
    if (repository == null) return;
    try {
      await repository.incrementPlayCount(trackId);
      final updated = await repository.trackById(trackId);
      if (updated != null && !_disposed) _replace(updated);
    } catch (_) {}
    _notify();
  }

  void _replace(MusicTrack updated) {
    _queue = [
      for (final track in _queue)
        if (track.id == updated.id) updated else track,
    ];
  }

  /// Full unload from [PlaybackTransport.stop]. The notification X does not
  /// call this, and it does not erase the saved snapshot.
  void _handleExternalStop() {
    if (_queue.isEmpty) return;
    _queue = const [];
    _origin = null;
    _index = 0;
    _position = Duration.zero;
    _playing = false;
    _notify();
  }

  void _onLibraryChanged() {
    _scheduleRestore();
  }

  void _scheduleRestore() {
    _restoreChain = _restoreChain.then((_) async {
      try {
        await _restoreWhenLibraryReady();
      } catch (_) {}
    });
  }

  Future<QueueSnapshotStore> _store() {
    final pending = _snapshotStore;
    if (pending != null) return pending;
    final injected = _injectedSnapshots;
    final opened = injected != null
        ? Future<QueueSnapshotStore>.value(injected)
        : QueueSnapshotStore.open();
    _snapshotStore = opened;
    return opened;
  }

  Future<void> _writeSnapshot() async {
    if (_disposed || _queue.isEmpty) return;
    try {
      final store = await _store();
      if (_disposed || _queue.isEmpty) return;
      await store.write(
        QueueSnapshot(
          tracks: [
            for (final track in _queue)
              QueueTrackRef(
                id: track.id,
                source: track.source,
                path: track.path,
              ),
          ],
          index: _index,
          position: _position,
          origin: _origin,
        ),
      );
    } catch (_) {}
  }

  /// Cold start only. A queue that is already loaded is the live player.
  Future<void> _restoreWhenLibraryReady() async {
    if (_restoreAttempted || _disposed) return;
    if (!library.ready) return;
    final repository = library.repository;
    if (repository == null) {
      _restoreAttempted = true;
      return;
    }
    _restoreAttempted = true;
    if (_queue.isNotEmpty) return;
    final generation = _loadGeneration;
    QueueSnapshot? snapshot;
    try {
      snapshot = (await _store()).read();
    } catch (_) {
      return;
    }
    if (snapshot == null || _disposed || generation != _loadGeneration) {
      return;
    }
    if (_queue.isNotEmpty) return;
    final resolved = await resolveQueueSnapshot(
      snapshot,
      (id, source, path) async {
        final byId = await repository.trackById(id);
        if (byId != null) return byId;
        return repository.trackByPath(source, path);
      },
    );
    if (_disposed || generation != _loadGeneration || _queue.isNotEmpty) {
      return;
    }
    if (resolved == null) {
      try {
        await (await _store()).clear();
      } catch (_) {}
      return;
    }
    _queue = resolved.tracks;
    _index = resolved.index;
    _position = snapshot.position;
    _origin = snapshot.origin;
    _playing = false;
    _duration = _metadataDuration(resolved.tracks[resolved.index]);
    _gate = ListenGate();
    _notify();
    final client = auth.client;
    if (client == null) return;
    try {
      await auth.ensureFreshSession();
    } catch (_) {}
    if (_disposed || generation != _loadGeneration || _queue.isEmpty) return;
    final fresh = auth.client ?? client;
    final headers = Map<String, String>.from(fresh.authHeaders);
    try {
      final transport = await _ensure();
      if (_disposed || generation != _loadGeneration) return;
      await transport.load(
        clips: [
          for (final track in _queue)
            PlaybackClip(
              uri: fresh.rawUri(track.path, source: track.source),
              headers: headers,
              track: track,
            ),
        ],
        index: _index,
        initialPosition: _position,
      );
    } catch (_) {}
  }

  Duration _metadataDuration(MusicTrack track) {
    final seconds = track.durationSeconds;
    if (seconds == null || seconds <= 0) return Duration.zero;
    return Duration(seconds: seconds);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    library.removeListener(_onLibraryChanged);
    _callbacks.onFavorite = null;
    _callbacks.onNotificationClosed = null;
    _callbacks.onStopped = null;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    // Shell disposal only. Removing the task while playing does not dispose
    // this controller: the media service keeps the engine.
    final transport = _transport;
    if (transport != null) unawaited(transport.stop());
    super.dispose();
  }
}
