import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:just_audio/just_audio.dart';

import '../library/library_models.dart';

/// Small icon for Android's media notification. A monochrome drawable, not
/// the adaptive launcher icon, which `startForeground` rejects.
const String androidMediaNotificationIcon = 'drawable/ic_stat_music_note';

/// Solid white heart. The current track is a favorite.
const String androidNotificationFavoriteIcon = 'drawable/ic_notif_favorite';

/// Outline white heart. The current track is not a favorite.
const String androidNotificationFavoriteOutlineIcon =
    'drawable/ic_notif_favorite_border';

/// White X for the notification close control. Same stop action as before.
const String androidNotificationCloseIcon = 'drawable/ic_notif_close';

/// Maps just_audio's state onto the media session.
///
/// While a queue is open, idle is reported as loading. audio_service treats
/// a transition into idle as "stop and remove the notification", which drops
/// the session during the gap before the first buffer.
AudioProcessingState mediaSessionProcessingState(
  ProcessingState state, {
  required bool queueOpen,
  required bool stopped,
  bool notificationHidden = false,
}) {
  // Idle is how audio_service removes the notification. The close control
  // uses that without unloading the player. An open queue that is still on
  // screen keeps reporting loading, so the gap before the first buffer does
  // not dismiss the session.
  if (notificationHidden) return AudioProcessingState.idle;
  switch (state) {
    case ProcessingState.idle:
      if (queueOpen && !stopped) return AudioProcessingState.loading;
      return AudioProcessingState.idle;
    case ProcessingState.loading:
      return AudioProcessingState.loading;
    case ProcessingState.buffering:
      return AudioProcessingState.buffering;
    case ProcessingState.ready:
      return AudioProcessingState.ready;
    case ProcessingState.completed:
      return AudioProcessingState.completed;
  }
}

/// Previous, system play/pause, next, favorite, and close.
///
/// [favorite] selects the heart: outline when the current track is not a
/// favorite, solid when it is. Close stays [MediaAction.stop] with an X
/// icon, not an extra custom button.
List<MediaControl> mediaSessionControls({
  required bool playing,
  required bool favorite,
}) {
  return [
    MediaControl.skipToPrevious,
    playing ? MediaControl.pause : MediaControl.play,
    MediaControl.skipToNext,
    MediaControl.custom(
      androidIcon: favorite
          ? androidNotificationFavoriteIcon
          : androidNotificationFavoriteOutlineIcon,
      label: 'Favorite',
      name: 'favorite',
    ),
    const MediaControl(
      androidIcon: androidNotificationCloseIcon,
      label: 'Close',
      action: MediaAction.stop,
    ),
  ];
}

/// One streamed file. [uri] is [FileBrowserClient.rawUri] without `inline`.
class PlaybackClip {
  const PlaybackClip({
    required this.uri,
    required this.headers,
    required this.track,
  });

  final Uri uri;
  final Map<String, String> headers;
  final MusicTrack track;
}

/// Notification callbacks. Replaced when a new shell owns playback.
class PlaybackCallbacks {
  Future<void> Function()? onFavorite;

  /// Notification X. Pauses and dismisses the notification. Does not clear
  /// the in-app queue.
  Future<void> Function()? onNotificationClosed;
  void Function()? onStopped;
}

/// What the queue controller needs from the player. Tests supply a fake.
abstract class PlaybackTransport {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;
  Stream<int?> get indexStream;
  Stream<int?> get androidSessionIdStream;

  Future<void> load({
    required List<PlaybackClip> clips,
    required int index,
    Duration initialPosition = Duration.zero,
  });
  Future<void> play();
  Future<void> pause();

  /// Removes the media notification without unloading the player.
  Future<void> hideNotification();
  Future<void> seek(Duration position);
  Future<void> skipToNext();
  Future<void> skipToPrevious();

  /// Full release used when the shell is disposed. The notification X does
  /// not call this.
  Future<void> stop();
  void updateCurrent(MusicTrack track);
}

/// just_audio queue plus the Android media session.
///
/// The player is created inside the audio handler. That handler runs in the
/// Flutter engine the media service keeps after the activity stops
/// (`AudioServiceFragmentActivity.shouldDestroyEngineWithHost` is false).
/// Android promotes the service to a media-playback foreground service when
/// playback is reported as playing, which is what keeps the HTTP stream
/// running with the screen off and the app in the background. This player
/// does not pause when the activity is paused.
///
/// [AudioService.init] can run once per process, so the player is shared and
/// later shells only replace [PlaybackCallbacks].
class JustAudioTransport implements PlaybackTransport {
  JustAudioTransport._(this._player, this._handler);

  static JustAudioTransport? _instance;
  static Future<JustAudioTransport>? _opening;

  final AudioPlayer _player;
  final MusicAudioHandler _handler;
  static var _notificationPermissionSettled = false;

  static Future<JustAudioTransport> attach(PlaybackCallbacks callbacks) async {
    final existing = _instance;
    if (existing != null) {
      existing._handler.callbacks = callbacks;
      return existing;
    }
    final pending = _opening;
    if (pending != null) {
      final created = await pending;
      created._handler.callbacks = callbacks;
      return created;
    }
    final future = _open(callbacks);
    _opening = future;
    try {
      final created = await future;
      _instance = created;
      return created;
    } finally {
      _opening = null;
    }
  }

  static Future<JustAudioTransport> _open(PlaybackCallbacks callbacks) async {
    await _configureMusicSession();
    late AudioPlayer player;
    final handler = await AudioService.init(
      builder: () {
        player = AudioPlayer();
        return MusicAudioHandler(player, callbacks);
      },
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.filebrowser_quantum_mobile.audio',
        androidNotificationChannelName: 'Music playback',
        androidNotificationIcon: androidMediaNotificationIcon,
        // Stay in the foreground while paused. A playing service is already a
        // foreground notification (not swipe-dismissible); combining the
        // ongoing flag with this is rejected by audio_service. Stop remains a
        // control. Android 12+ cannot start the service again from the
        // background, so leaving the foreground on pause would drop it.
        androidStopForegroundOnPause: false,
      ),
    );
    return JustAudioTransport._(player, handler);
  }

  /// Media usage and a full audio-focus gain. A speech session is what gets
  /// paused when the activity leaves the foreground.
  static Future<void> _configureMusicSession() async {
    if (!Platform.isAndroid) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(AudioSessionConfiguration.music());
    } catch (_) {}
  }

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<int?> get indexStream => _player.currentIndexStream;

  @override
  Stream<int?> get androidSessionIdStream =>
      _player.androidAudioSessionIdStream;

  @override
  Future<void> load({
    required List<PlaybackClip> clips,
    required int index,
    Duration initialPosition = Duration.zero,
  }) async {
    await _requestNotificationPermission();
    _handler.openQueue(clips);
    final children = [
      for (final clip in clips)
        AudioSource.uri(clip.uri, headers: clip.headers, tag: clip.track),
    ];
    await _player.setAudioSource(
      ConcatenatingAudioSource(useLazyPreparation: true, children: children),
      initialIndex: index,
      initialPosition: initialPosition,
    );
    _handler.publish();
  }

  /// Android 13+ can hide the media notification until this is granted.
  /// Asked before playback when it is not granted. A denial or a failure
  /// must not skip the session: the foreground service can still run.
  Future<void> _requestNotificationPermission() async {
    if (_notificationPermissionSettled || !Platform.isAndroid) return;
    try {
      final permissions = FileDownloader().permissions;
      final status = await permissions.status(PermissionType.notifications);
      if (status != PermissionStatus.granted) {
        await permissions.request(PermissionType.notifications);
      }
      _notificationPermissionSettled = true;
    } catch (_) {}
  }

  @override
  Future<void> play() => _handler.play();

  @override
  Future<void> pause() => _handler.pause();

  @override
  Future<void> hideNotification() async {
    _handler.hideNotification();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  /// Unloads the player. Logout and shell disposal use this. Swiping the
  /// task away while playback is running does not: the activity host keeps
  /// the engine, and this method is not called from [onTaskRemoved].
  @override
  Future<void> stop() => _handler.shutdown();

  @override
  void updateCurrent(MusicTrack track) {
    for (var i = 0; i < _handler.tracks.length; i++) {
      if (_handler.tracks[i].id == track.id) _handler.tracks[i] = track;
    }
    _handler.publish();
  }
}

/// Foreground media session. The notification is Android's media notification.
///
/// Removing the app from recents while audio is playing does not stop this
/// handler. [onTaskRemoved] stays a no-op and the service is
/// `stopWithTask="false"`, so the live queue keeps playing in memory.
class MusicAudioHandler extends BaseAudioHandler with SeekHandler {
  MusicAudioHandler(this._player, this.callbacks) {
    _player.playbackEventStream.listen((_) => publish());
    _player.playingStream.listen((_) => publish());
    _player.currentIndexStream.listen((_) => publish());
  }

  final AudioPlayer _player;
  PlaybackCallbacks callbacks;
  List<MusicTrack> tracks = [];
  var _stopped = false;
  var _notificationHidden = false;

  void openQueue(List<PlaybackClip> clips) {
    _stopped = false;
    _notificationHidden = false;
    tracks = [for (final clip in clips) clip.track];
    queue.add([
      for (var i = 0; i < tracks.length; i++) _item(tracks[i], i),
    ]);
  }

  void publish() {
    final index = _player.currentIndex ?? 0;
    final track = index >= 0 && index < tracks.length ? tracks[index] : null;
    if (track != null) {
      mediaItem.add(_item(track, index));
    }
    playbackState.add(_state());
  }

  MediaItem _item(MusicTrack track, int index) {
    final seconds = track.durationSeconds;
    return MediaItem(
      id: '${track.id}:$index',
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: seconds == null ? _player.duration : Duration(seconds: seconds),
      artUri: _artUri(track.albumArt),
      extras: <String, dynamic>{'favorite': track.favorite},
    );
  }

  PlaybackState _state() {
    final playing = _player.playing;
    final index = _player.currentIndex ?? 0;
    final track = index >= 0 && index < tracks.length ? tracks[index] : null;
    return PlaybackState(
      controls: mediaSessionControls(
        playing: playing,
        favorite: track?.favorite ?? false,
      ),
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: mediaSessionProcessingState(
        _player.processingState,
        queueOpen: tracks.isNotEmpty,
        stopped: _stopped,
        notificationHidden: _notificationHidden,
      ),
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _player.currentIndex,
    );
  }

  @override
  Future<void> play() async {
    _notificationHidden = false;
    await _player.play();
    publish();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    publish();
  }

  /// Drop the notification and leave the player paused on the same queue.
  ///
  /// Reporting idle is what removes the foreground notification. Tracks and
  /// the just_audio source stay loaded, so the next play resumes them.
  void hideNotification() {
    _notificationHidden = true;
    publish();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  @override
  Future<void> skipToQueueItem(int index) =>
      _player.seek(Duration.zero, index: index);

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == 'favorite') await callbacks.onFavorite?.call();
  }

  /// Notification X. Pause and dismiss the notification. Does not unload the
  /// queue or tell the in-app player to go empty.
  @override
  Future<void> stop() async {
    final closed = callbacks.onNotificationClosed;
    if (closed != null) {
      await closed();
      return;
    }
    _notificationHidden = true;
    await _player.pause();
    publish();
  }

  /// Shell disposal. Unloads the player. Not used for the notification X,
  /// and not used when the task is removed while playback is running.
  Future<void> shutdown() async {
    _stopped = true;
    _notificationHidden = true;
    tracks = [];
    await _player.stop();
    await super.stop();
    callbacks.onStopped?.call();
  }

  @override
  Future<void> onTaskRemoved() async {
    // The task can go away while audio is playing. Leave the foreground
    // service and the loaded queue running.
  }
}

Uri? _artUri(String? art) {
  if (art == null || art.isEmpty) return null;
  if (art.startsWith('http://') || art.startsWith('https://')) {
    return Uri.tryParse(art);
  }
  return Uri.file(art);
}
