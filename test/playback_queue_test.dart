import 'dart:async';

import 'package:filebrowser_mobile/src/api/filebrowser_client.dart';
import 'package:filebrowser_mobile/src/auth/auth_controller.dart';
import 'package:filebrowser_mobile/src/data/preferences_store.dart';
import 'package:filebrowser_mobile/src/library/library.dart';
import 'package:filebrowser_mobile/src/playback/playback_controller.dart';
import 'package:filebrowser_mobile/src/playback/playback_transport.dart';
import 'package:filebrowser_mobile/src/playback/queue_origin.dart';
import 'package:filebrowser_mobile/src/playback/queue_snapshot.dart';
import 'package:filebrowser_mobile/src/ui/library_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('the close action pauses and does not clear the queue', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = QueueSnapshotStore(prefs);
    final transport = _FakeTransport();
    addTearDown(transport.close);
    final playback = PlaybackController(
      auth: _Auth(_client(), PreferencesStore(prefs)),
      library: LibraryController(),
      transport: transport,
      snapshots: store,
    );
    addTearDown(playback.dispose);
    await playback.restoreSettled;

    await playback.playTracks(
      [
        _track(id: 1, title: 'First'),
        _track(id: 2, path: '/Music/b.mp3', title: 'Second'),
      ],
      origin: const AllSongsOrigin(),
      startIndex: 1,
    );
    transport.positions.add(const Duration(seconds: 12));
    await playback.close();

    expect(transport.pauses, 1);
    expect(transport.hides, 1);
    expect(transport.stops, 0);
    expect(playback.playing, isFalse);
    expect(playback.index, 1);
    expect(playback.position, const Duration(seconds: 12));
    expect(playback.queue.map((track) => track.id), [1, 2]);
    expect(playback.current?.title, 'Second');

    final saved = store.read();
    expect(saved, isNotNull);
    expect(saved!.tracks.map((track) => track.id), [1, 2]);
    expect(saved.index, 1);
    expect(saved.position, const Duration(seconds: 12));
  });

  test('a saved queue restores the same tracks and index', () async {
    final harness = await _library();
    addTearDown(harness.repo.close);
    addTearDown(harness.library.dispose);
    final amy = await _add(harness.repo, harness.rootId, 'Amy');
    final zed = await _add(harness.repo, harness.rootId, 'Zed');
    await harness.store.write(
      QueueSnapshot(
        tracks: [
          QueueTrackRef(id: zed.id, source: zed.source, path: zed.path),
          QueueTrackRef(id: amy.id, source: amy.source, path: amy.path),
        ],
        index: 1,
        position: const Duration(seconds: 15),
        origin: const AllSongsOrigin(),
      ),
    );

    final transport = _FakeTransport();
    addTearDown(transport.close);
    final playback = PlaybackController(
      auth: _Auth(harness.client, harness.prefs),
      library: harness.library,
      transport: transport,
      snapshots: harness.store,
    );
    addTearDown(playback.dispose);
    await playback.restoreSettled;

    expect(playback.queue.map((track) => track.id), [zed.id, amy.id]);
    expect(playback.index, 1);
    expect(playback.current?.title, 'Amy');
    expect(playback.position, const Duration(seconds: 15));
    expect(playback.playing, isFalse);
    expect(playback.origin, isA<AllSongsOrigin>());
    expect(transport.plays, 0);
    expect(transport.stops, 0);
    expect(transport.loadedIndex, 1);
    expect(transport.loadedPosition, const Duration(seconds: 15));
    expect(transport.loaded.map((clip) => clip.track.id), [zed.id, amy.id]);
  });

  test('a deleted saved track is skipped', () async {
    final harness = await _library();
    addTearDown(harness.repo.close);
    addTearDown(harness.library.dispose);
    final amy = await _add(harness.repo, harness.rootId, 'Amy');
    final zed = await _add(harness.repo, harness.rootId, 'Zed');
    await harness.store.write(
      QueueSnapshot(
        tracks: [
          QueueTrackRef(id: zed.id, source: zed.source, path: zed.path),
          const QueueTrackRef(
            id: 99999,
            source: 'disk',
            path: '/Music/gone.mp3',
          ),
          QueueTrackRef(id: amy.id, source: amy.source, path: amy.path),
        ],
        index: 2,
        position: const Duration(seconds: 4),
        origin: const FavoritesOrigin(),
      ),
    );

    final transport = _FakeTransport();
    addTearDown(transport.close);
    final playback = PlaybackController(
      auth: _Auth(harness.client, harness.prefs),
      library: harness.library,
      transport: transport,
      snapshots: harness.store,
    );
    addTearDown(playback.dispose);
    await playback.restoreSettled;

    expect(playback.queue.map((track) => track.title), ['Zed', 'Amy']);
    expect(playback.index, 1);
    expect(playback.current?.id, amy.id);
    expect(playback.playing, isFalse);
    expect(transport.plays, 0);
  });

  test('a saved queue with no remaining tracks leaves the player empty',
      () async {
    final harness = await _library();
    addTearDown(harness.repo.close);
    addTearDown(harness.library.dispose);
    await harness.store.write(
      const QueueSnapshot(
        tracks: [
          QueueTrackRef(id: 404, source: 'disk', path: '/Music/gone.mp3'),
        ],
        index: 0,
        position: Duration(seconds: 3),
      ),
    );

    final transport = _FakeTransport();
    addTearDown(transport.close);
    final playback = PlaybackController(
      auth: _Auth(harness.client, harness.prefs),
      library: harness.library,
      transport: transport,
      snapshots: harness.store,
    );
    addTearDown(playback.dispose);
    await playback.restoreSettled;

    expect(playback.hasQueue, isFalse);
    expect(playback.playing, isFalse);
    expect(transport.plays, 0);
    expect(transport.loaded, isEmpty);
    expect(harness.store.read(), isNull);
  });
}

FileBrowserClient _client() {
  return FileBrowserClient(baseUrl: 'https://example.com')
    ..adoptToken('tok')
    ..setSource('disk');
}

Future<
    ({
      LibraryRepository repo,
      LibraryController library,
      QueueSnapshotStore store,
      PreferencesStore prefs,
      FileBrowserClient client,
      int rootId,
    })> _library() async {
  SharedPreferences.setMockInitialValues({});
  final shared = await SharedPreferences.getInstance();
  final prefs = PreferencesStore(shared);
  final repo = await LibraryRepository.open(
    path: inMemoryDatabasePath,
    factoryOverride: databaseFactoryFfiNoIsolate,
  );
  final root = await repo.addRoot(
    source: 'disk',
    path: '/Music',
    kind: LibraryKind.music,
  );
  return (
    repo: repo,
    library: LibraryController(repository: repo),
    store: QueueSnapshotStore(shared),
    prefs: prefs,
    client: _client(),
    rootId: root.id,
  );
}

Future<MusicTrack> _add(LibraryRepository repo, int rootId, String title) {
  return repo.upsertTrack(
    TrackWrite(
      rootId: rootId,
      source: 'disk',
      path: '/Music/$title.mp3',
      folderPath: '/Music',
      name: '$title.mp3',
      size: 10,
      title: title,
      artist: 'Artist',
      album: 'Album',
    ),
  );
}

MusicTrack _track({
  required int id,
  String path = '/Music/a.mp3',
  String title = 'Song',
}) {
  return MusicTrack(
    id: id,
    rootId: 1,
    source: 'disk',
    path: path,
    folderPath: '/Music',
    name: path.split('/').last,
    size: 10,
    title: title,
    artist: 'Artist',
    album: 'Album',
    favorite: false,
    playCount: 0,
    metadataPending: false,
  );
}

class _Auth extends AuthController {
  _Auth(this._client, PreferencesStore prefs) : super(prefs: prefs);

  final FileBrowserClient _client;

  @override
  FileBrowserClient? get client => _client;

  @override
  Future<void> ensureFreshSession() async {}
}

class _FakeTransport implements PlaybackTransport {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final durations = StreamController<Duration?>.broadcast(sync: true);
  final playing = StreamController<bool>.broadcast(sync: true);
  final indexes = StreamController<int?>.broadcast(sync: true);
  final sessions = StreamController<int?>.broadcast(sync: true);

  int plays = 0;
  int pauses = 0;
  int hides = 0;
  int stops = 0;
  List<PlaybackClip> loaded = const [];
  int loadedIndex = 0;
  Duration loadedPosition = Duration.zero;

  @override
  Stream<Duration> get positionStream => positions.stream;

  @override
  Stream<Duration?> get durationStream => durations.stream;

  @override
  Stream<bool> get playingStream => playing.stream;

  @override
  Stream<int?> get indexStream => indexes.stream;

  @override
  Stream<int?> get androidSessionIdStream => sessions.stream;

  @override
  Future<void> load({
    required List<PlaybackClip> clips,
    required int index,
    Duration initialPosition = Duration.zero,
  }) async {
    loaded = clips;
    loadedIndex = index;
    loadedPosition = initialPosition;
  }

  @override
  Future<void> play() async {
    plays++;
  }

  @override
  Future<void> pause() async {
    pauses++;
  }

  @override
  Future<void> hideNotification() async {
    hides++;
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> skipToNext() async {}

  @override
  Future<void> skipToPrevious() async {}

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  void updateCurrent(MusicTrack track) {}

  Future<void> close() async {
    await positions.close();
    await durations.close();
    await playing.close();
    await indexes.close();
    await sessions.close();
  }
}
