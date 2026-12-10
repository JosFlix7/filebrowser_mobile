import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../library/library_models.dart';
import 'queue_origin.dart';

/// One queue entry stored as the library row id plus source and path.
///
/// Restore prefers the id and falls back to source and path when the row was
/// rewritten. A track that is gone from the index is skipped.
class QueueTrackRef {
  const QueueTrackRef({
    required this.id,
    required this.source,
    required this.path,
  });

  final int id;
  final String source;
  final String path;

  Map<String, Object?> toJson() => {
        'id': id,
        'source': source,
        'path': path,
      };
}

/// Last queue, written so a later process can rebuild it while paused.
///
/// The track order is the queue order, including a shuffle already applied.
class QueueSnapshot {
  const QueueSnapshot({
    required this.tracks,
    required this.index,
    required this.position,
    this.origin,
  });

  final List<QueueTrackRef> tracks;
  final int index;
  final Duration position;
  final QueueOrigin? origin;

  Map<String, Object?> toJson() => {
        'tracks': [for (final track in tracks) track.toJson()],
        'index': index,
        'positionMs': position.inMilliseconds,
        if (origin != null) 'origin': encodeQueueOrigin(origin!),
      };
}

/// SharedPreferences copy of [QueueSnapshot]. Not a second live queue.
class QueueSnapshotStore {
  QueueSnapshotStore(this._prefs);

  static const key = 'playback_queue_snapshot';

  final SharedPreferences _prefs;

  static Future<QueueSnapshotStore> open() async =>
      QueueSnapshotStore(await SharedPreferences.getInstance());

  QueueSnapshot? read() {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    return decodeQueueSnapshot(raw);
  }

  Future<void> write(QueueSnapshot snapshot) {
    return _prefs.setString(key, jsonEncode(snapshot.toJson()));
  }

  Future<void> clear() => _prefs.remove(key);
}

QueueSnapshot? decodeQueueSnapshot(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final tracks = <QueueTrackRef>[];
    final rawTracks = decoded['tracks'];
    if (rawTracks is! List) return null;
    for (final entry in rawTracks) {
      if (entry is! Map) continue;
      final id = entry['id'];
      final source = entry['source'];
      final path = entry['path'];
      if (id is! int || source is! String || path is! String) continue;
      if (source.isEmpty || path.isEmpty) continue;
      tracks.add(QueueTrackRef(id: id, source: source, path: path));
    }
    if (tracks.isEmpty) return null;
    final rawIndex = decoded['index'];
    final rawPosition = decoded['positionMs'];
    final originRaw = decoded['origin'];
    return QueueSnapshot(
      tracks: tracks,
      index: rawIndex is int ? rawIndex : 0,
      position: rawPosition is int && rawPosition > 0
          ? Duration(milliseconds: rawPosition)
          : Duration.zero,
      origin: originRaw is Map
          ? decodeQueueOrigin(originRaw.cast<String, Object?>())
          : null,
    );
  } catch (_) {
    return null;
  }
}

/// Rebuilds the queue in saved order. Missing rows are skipped.
///
/// The index stays on the same track when it is still there. Otherwise it
/// moves to the next remaining track, or the last one.
Future<({List<MusicTrack> tracks, int index})?> resolveQueueSnapshot(
  QueueSnapshot snapshot,
  Future<MusicTrack?> Function(int id, String source, String path) lookup,
) async {
  final tracks = <MusicTrack>[];
  int? sameIndex;
  int? laterIndex;
  for (var i = 0; i < snapshot.tracks.length; i++) {
    final ref = snapshot.tracks[i];
    final track = await lookup(ref.id, ref.source, ref.path);
    if (track == null) continue;
    final at = tracks.length;
    tracks.add(track);
    if (i == snapshot.index) {
      sameIndex = at;
    } else if (laterIndex == null && i > snapshot.index) {
      laterIndex = at;
    }
  }
  if (tracks.isEmpty) return null;
  return (tracks: tracks, index: sameIndex ?? laterIndex ?? tracks.length - 1);
}

Map<String, Object?> encodeQueueOrigin(QueueOrigin origin) {
  return switch (origin) {
    AllSongsOrigin() => {'type': 'all'},
    FolderOrigin(:final source, :final path) => {
        'type': 'folder',
        'source': source,
        'path': path,
      },
    FoldersOrigin(:final roots) => {
        'type': 'folders',
        'roots': [
          for (final root in roots) {'source': root.source, 'path': root.path},
        ],
      },
    AlbumsOrigin() => {'type': 'albums'},
    ArtistsOrigin() => {'type': 'artists'},
    AlbumOrigin(:final album, :final artist) => {
        'type': 'album',
        'album': album,
        'artist': artist,
      },
    ArtistOrigin(:final artist) => {'type': 'artist', 'artist': artist},
    PlaylistOrigin(:final id, :final name) => {
        'type': 'playlist',
        'id': id,
        'name': name,
      },
    PlaylistsOrigin() => {'type': 'playlists'},
    MostPlayedOrigin() => {'type': 'mostPlayed'},
    FavoritesOrigin() => {'type': 'favorites'},
    SearchOrigin(:final query) => {'type': 'search', 'query': query},
  };
}

QueueOrigin? decodeQueueOrigin(Map<String, Object?> json) {
  final type = json['type'];
  switch (type) {
    case 'all':
      return const AllSongsOrigin();
    case 'folder':
      final source = json['source'];
      final path = json['path'];
      if (source is! String || path is! String) return null;
      return FolderOrigin(source: source, path: path);
    case 'folders':
      final rawRoots = json['roots'];
      final roots = <FolderRoot>[];
      if (rawRoots is List) {
        for (final entry in rawRoots) {
          if (entry is! Map) continue;
          final source = entry['source'];
          final path = entry['path'];
          if (source is! String || path is! String) continue;
          roots.add(FolderRoot(source: source, path: path));
        }
      }
      return FoldersOrigin(roots);
    case 'albums':
      return const AlbumsOrigin();
    case 'artists':
      return const ArtistsOrigin();
    case 'album':
      final album = json['album'];
      final artist = json['artist'];
      if (album is! String || artist is! String) return null;
      return AlbumOrigin(album: album, artist: artist);
    case 'artist':
      final artist = json['artist'];
      if (artist is! String) return null;
      return ArtistOrigin(artist);
    case 'playlist':
      final id = json['id'];
      final name = json['name'];
      if (id is! int || name is! String) return null;
      return PlaylistOrigin(id: id, name: name);
    case 'playlists':
      return const PlaylistsOrigin();
    case 'mostPlayed':
      return const MostPlayedOrigin();
    case 'favorites':
      return const FavoritesOrigin();
    case 'search':
      final query = json['query'];
      if (query is! String) return null;
      return SearchOrigin(query);
    default:
      return null;
  }
}
