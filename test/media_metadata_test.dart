import 'package:filebrowser_mobile/src/api/media_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses files[].metadata camelCase tags and keeps album art', () {
    final listing = FbMediaListing.fromJson({
      'type': 'directory',
      'files': [
        {
          'name': 'song.mp3',
          'metadata': {
            'title': 'Song',
            'artist': 'Artist',
            'album': 'Album',
            'track': 4,
            'duration': 180,
            'bitrate': 320000,
            'sampleRate': 44100,
            'codec': 'mp3',
            'albumArt': 'aGk=',
          },
        },
      ],
    });
    final meta = listing.items.single.metadata!;
    expect(meta.title, 'Song');
    expect(meta.artist, 'Artist');
    expect(meta.album, 'Album');
    expect(meta.track, 4);
    expect(meta.durationSeconds, 180);
    expect(meta.bitrate, 320000);
    expect(meta.sampleRate, 44100);
    expect(meta.codec, 'mp3');
    expect(meta.albumArt, 'aGk=');
  });

  test('reads items[] and snake_case fields when files is absent', () {
    final listing = FbMediaListing.fromJson({
      'items': [
        {
          'name': 'a.mp3',
          'path': '/Music/a.mp3',
          'metadata': {
            'title': 'T',
            'track_number': '2',
            'duration_seconds': 9,
            'sample_rate': 48000,
            'bit_rate': 256,
            'codec': 'aac',
          },
        },
      ],
    });
    final entry = listing.items.single;
    expect(entry.path, '/Music/a.mp3');
    expect(entry.metadata!.track, 2);
    expect(entry.metadata!.durationSeconds, 9);
    expect(entry.metadata!.sampleRate, 48000);
    expect(entry.metadata!.bitrate, 256);
    expect(entry.metadata!.codec, 'aac');
  });

  test('prefers files over a duplicate items entry', () {
    final listing = FbMediaListing.fromJson({
      'files': [
        {
          'name': 'a.mp3',
          'metadata': {'title': 'From files'},
        },
      ],
      'items': [
        {
          'name': 'a.mp3',
          'metadata': {'title': 'From items'},
        },
      ],
    });
    expect(listing.items.single.metadata!.title, 'From files');
  });

  test('drops a bad album-art shape and a zero track without throwing', () {
    final listing = FbMediaListing.fromJson({
      'files': [
        {
          'name': 'a.mp3',
          'metadata': {
            'track': 0,
            'duration': -1,
            'bitrate': 'nope',
            'albumArt': {'unexpected': true},
          },
        },
        {'name': 'b.mp3', 'metadata': 'nope'},
        'not-a-file',
      ],
    });
    expect(listing.items, hasLength(2));
    expect(listing.items.first.metadata!.track, isNull);
    expect(listing.items.first.metadata!.durationSeconds, isNull);
    expect(listing.items.first.metadata!.bitrate, isNull);
    expect(listing.items.first.metadata!.albumArt, isNull);
    expect(listing.items.last.metadata, isNull);
  });

  test('keeps a JSON byte list and a single-file metadata body', () {
    final directory = FbMediaListing.fromJson({
      'files': [
        {
          'name': 'a.mp3',
          'metadata': {
            'albumArt': [1, 2, 3, 4],
            'durationMs': 2500,
          },
        },
      ],
    });
    expect(directory.items.single.metadata!.albumArt, [1, 2, 3, 4]);
    expect(directory.items.single.metadata!.durationSeconds, 3);

    final file = FbMediaListing.fromJson({
      'name': 'solo.flac',
      'type': 'audio/flac',
      'metadata': {'title': 'Solo', 'codec': 'flac'},
    });
    expect(file.items.single.name, 'solo.flac');
    expect(file.items.single.metadata!.title, 'Solo');
    expect(file.items.single.metadata!.codec, 'flac');
  });
}
