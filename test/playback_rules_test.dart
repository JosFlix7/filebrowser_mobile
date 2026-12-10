import 'dart:async';

import 'package:filebrowser_mobile/src/api/filebrowser_client.dart';
import 'package:filebrowser_mobile/src/auth/auth_controller.dart';
import 'package:filebrowser_mobile/src/data/preferences_store.dart';
import 'package:filebrowser_mobile/src/library/library_models.dart';
import 'package:filebrowser_mobile/src/playback/playback_controller.dart';
import 'package:filebrowser_mobile/src/playback/playback_rules.dart';
import 'package:filebrowser_mobile/src/playback/playback_transport.dart';
import 'package:filebrowser_mobile/src/playback/queue_origin.dart';
import 'package:filebrowser_mobile/src/ui/library_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('queue index is 1-based inside the current queue', () {
    expect(formatQueueIndex(1, 803), '2/803');
    expect(formatQueueIndex(0, 1), '1/1');
    expect(formatQueueIndex(802, 803), '803/803');
    expect(formatQueueIndex(-1, 4), '0/0');
    expect(formatQueueIndex(0, 0), '0/0');
  });

  test('audio quality uses kHz, kbps, and a lower-case format', () {
    expect(
      formatAudioQuality(sampleRate: 44100, bitrate: 320000, codec: 'MP3'),
      '44.1 kHz 320 kbps mp3',
    );
    expect(
      formatAudioQuality(sampleRate: 48000, bitrate: 256000, codec: 'flac'),
      '48 kHz 256 kbps flac',
    );
    expect(
      formatAudioQuality(sampleRate: 44100, bitrate: 320, codec: null),
      '44.1 kHz 320 kbps',
    );
    expect(formatAudioQuality(), '');
  });

  test('album tracks put missing numbers last and artists sort by name', () {
    final numbered = _track(id: 1, title: 'B', trackNumber: 2);
    final earlier = _track(id: 2, title: 'A', trackNumber: 1);
    final missing = _track(id: 3, title: 'C');
    final tracks = [missing, numbered, earlier]..sort(compareAlbumTracks);
    expect(tracks.map((track) => track.title), ['A', 'B', 'C']);

    final artists = [
      const MusicArtistGroup(artist: 'beta', trackCount: 1),
      const MusicArtistGroup(artist: 'Alpha', trackCount: 2),
    ]..sort(compareArtists);
    expect(artists.map((artist) => artist.artist), ['Alpha', 'beta']);
  });

  test('a listen counts once when playback reaches halfway', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.create();
    final client = FileBrowserClient(baseUrl: 'https://example.com')
      ..adoptToken('tok')
      ..setSource('disk');
    final auth = _Auth(client, prefs);
    final transport = _FakeTransport();
    addTearDown(transport.close);
    final counts = <int>[];
    final playback = PlaybackController(
      auth: auth,
      library: LibraryController(),
      transport: transport,
      onListenCounted: (id) async => counts.add(id),
    );
    addTearDown(playback.dispose);

    await playback.playTracks(
      [
        _track(id: 1, durationSeconds: 100),
        _track(id: 2, path: '/Music/b.mp3', durationSeconds: 100),
      ],
      origin: const AllSongsOrigin(),
    );
    transport.durations.add(const Duration(seconds: 100));
    transport.positions.add(const Duration(seconds: 49));
    expect(counts, isEmpty);
    transport.positions.add(const Duration(seconds: 50));
    expect(counts, [1]);
    transport.positions.add(const Duration(seconds: 90));
    expect(counts, [1]);

    transport.indexes.add(1);
    transport.positions.add(const Duration(seconds: 50));
    expect(counts, [1, 2]);
    expect(playback.queueLabel, '2/2');
  });
}

MusicTrack _track({
  required int id,
  String path = '/Music/a.mp3',
  String title = 'Song',
  int? trackNumber,
  int? durationSeconds,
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
    trackNumber: trackNumber,
    durationSeconds: durationSeconds,
    codec: 'mp3',
    sampleRate: 44100,
    bitrate: 320000,
  );
}

class _Auth extends AuthController {
  _Auth(this._client, PreferencesStore prefs) : super(prefs: prefs);

  final FileBrowserClient _client;

  @override
  FileBrowserClient? get client => _client;
}

class _FakeTransport implements PlaybackTransport {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final durations = StreamController<Duration?>.broadcast(sync: true);
  final playing = StreamController<bool>.broadcast(sync: true);
  final indexes = StreamController<int?>.broadcast(sync: true);
  final sessions = StreamController<int?>.broadcast(sync: true);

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
  }) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> hideNotification() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> skipToNext() async {}

  @override
  Future<void> skipToPrevious() async {}

  @override
  Future<void> stop() async {}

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
