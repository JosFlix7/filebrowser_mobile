import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../api/models.dart';
import 'gallery_order.dart';
import 'library_models.dart';
import 'library_paths.dart';
import 'library_schema.dart';

/// SQLite store for gallery albums, music tracks, and on-phone playlists.
///
/// Scans go through MediaScanner. This type is what the UI reads, and it is
/// also where favorites, play counts, and playlist edits are written.
class LibraryRepository {
  LibraryRepository._(this._db);

  final Database _db;

  /// Opens the on-device database, creating it on first use.
  ///
  /// [path] defaults to `library/library.db` under the app documents
  /// directory. Tests pass [inMemoryDatabasePath] and a [factoryOverride]
  /// from `sqflite_common_ffi`.
  static Future<LibraryRepository> open({
    String? path,
    DatabaseFactory? factoryOverride,
  }) async {
    final dbPath = path ?? await _defaultPath();
    if (dbPath != inMemoryDatabasePath) {
      await Directory(p.dirname(dbPath)).create(recursive: true);
    }
    final opener = factoryOverride ?? databaseFactory;
    final db = await opener.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: librarySchemaVersion,
        singleInstance: dbPath != inMemoryDatabasePath,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await createLibrarySchema(db);
        },
      ),
    );
    await db.execute('PRAGMA foreign_keys = ON');
    return LibraryRepository._(db);
  }

  static Future<String> _defaultPath() async {
    final docs = await getApplicationDocumentsDirectory();
    return p.join(docs.path, 'library', 'library.db');
  }

  Future<void> close() => _db.close();

  /// Inserts a root, or returns the existing row when the same source, path,
  /// and kind were already chosen. [path] is stored canonical.
  Future<LibraryRoot> addRoot({
    required String source,
    required String path,
    required LibraryKind kind,
  }) async {
    final trimmedSource = source.trim();
    if (trimmedSource.isEmpty) {
      throw ArgumentError.value(source, 'source', 'must not be empty');
    }
    final storedPath = canonicalPath(path);
    final existing = await _db.query(
      'roots',
      where: 'source = ? AND path = ? AND kind = ?',
      whereArgs: [trimmedSource, storedPath, kind.name],
      limit: 1,
    );
    if (existing.isNotEmpty) return LibraryRoot.fromRow(existing.single);
    final id = await _db.insert('roots', {
      'source': trimmedSource,
      'path': storedPath,
      'kind': kind.name,
    });
    return LibraryRoot(
      id: id,
      source: trimmedSource,
      path: storedPath,
      kind: kind,
    );
  }

  /// Deletes a root. Albums, album items, and tracks indexed from it go with
  /// it, and playlist entries that referenced those tracks are removed. The
  /// playlist itself stays.
  Future<void> removeRoot(int id) async {
    await _db.delete('roots', where: 'id = ?', whereArgs: [id]);
  }

  Future<LibraryRoot?> rootById(int id) async {
    final rows = await _db.query(
      'roots',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LibraryRoot.fromRow(rows.single);
  }

  Future<List<LibraryRoot>> listRoots({LibraryKind? kind}) async {
    final rows = await _db.query(
      'roots',
      where: kind == null ? null : 'kind = ?',
      whereArgs: kind == null ? null : [kind.name],
      orderBy: 'id ASC',
    );
    return [for (final row in rows) LibraryRoot.fromRow(row)];
  }

  Future<List<GalleryAlbum>> listAlbums({int? rootId, String? source}) async {
    final where = <String>[];
    final args = <Object>[];
    if (rootId != null) {
      where.add('albums.root_id = ?');
      args.add(rootId);
    }
    if (source != null) {
      where.add('albums.source = ?');
      args.add(source);
    }
    // Cover size and modified come from the item row. They are not stored on
    // albums, and they change the preview cache key when the file changes.
    final rows = await _db.rawQuery(
      '''
SELECT
  albums.id AS id,
  albums.root_id AS root_id,
  albums.source AS source,
  albums.path AS path,
  albums.name AS name,
  albums.item_count AS item_count,
  albums.cover_path AS cover_path,
  album_items.size AS cover_size,
  album_items.modified AS cover_modified
FROM albums
LEFT JOIN album_items
  ON album_items.album_id = albums.id
 AND album_items.path = albums.cover_path
${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
''',
      args,
    );
    final stamps = await _db.query(
      'album_items',
      columns: ['album_id', 'modified'],
    );
    final modifiedByAlbum = <int, List<String?>>{};
    for (final row in stamps) {
      (modifiedByAlbum[libraryInt(row['album_id'])] ??= []).add(
        libraryStringOrNull(row['modified']),
      );
    }
    final albums = [
      for (final row in rows)
        GalleryAlbum.fromRow({
          ...row,
          'newest_modified': newestGalleryModified(
            modifiedByAlbum[libraryInt(row['id'])] ?? const <String?>[],
          ),
        }),
    ];
    albums.sort((a, b) {
      final byName = naturalCompare(a.name, b.name);
      if (byName != 0) return byName;
      return naturalCompare(a.path, b.path);
    });
    return albums;
  }

  Future<GalleryAlbum?> albumById(int id) async {
    final rows = await _db.query(
      'albums',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return GalleryAlbum.fromRow(rows.single);
  }

  /// Direct media children of an album, in natural name order.
  Future<List<GalleryItem>> albumItems(int albumId) async {
    final rows = await _db.query(
      'album_items',
      where: 'album_id = ?',
      whereArgs: [albumId],
    );
    final items = [for (final row in rows) GalleryItem.fromRow(row)];
    items.sort((a, b) => naturalCompare(a.name, b.name));
    return items;
  }

  Future<GalleryAlbum> upsertAlbum({
    required int rootId,
    required String source,
    required String path,
    required String name,
  }) async {
    final storedPath = canonicalPath(path);
    final existing = await _db.query(
      'albums',
      where: 'source = ? AND path = ?',
      whereArgs: [source, storedPath],
      limit: 1,
    );
    if (existing.isEmpty) {
      final id = await _db.insert('albums', {
        'root_id': rootId,
        'source': source,
        'path': storedPath,
        'name': name,
        'item_count': 0,
        'cover_path': null,
      });
      return (await albumById(id))!;
    }
    final id = libraryInt(existing.single['id']);
    await _db.update(
      'albums',
      {'root_id': rootId, 'name': name},
      where: 'id = ?',
      whereArgs: [id],
    );
    return (await albumById(id))!;
  }

  Future<void> updateAlbumSummary(
    int albumId, {
    required int itemCount,
    required String? coverPath,
  }) async {
    await _db.update(
      'albums',
      {'item_count': itemCount, 'cover_path': coverPath},
      where: 'id = ?',
      whereArgs: [albumId],
    );
  }

  Future<GalleryItem?> albumItemByPath(int albumId, String path) async {
    final rows = await _db.query(
      'album_items',
      where: 'album_id = ? AND path = ?',
      whereArgs: [albumId, canonicalPath(path)],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return GalleryItem.fromRow(rows.single);
  }

  Future<void> upsertAlbumItem({
    required int albumId,
    required String source,
    required String path,
    required String name,
    required int size,
    required String? modified,
    required GalleryMediaKind kind,
  }) async {
    final storedPath = canonicalPath(path);
    final existing = await _db.query(
      'album_items',
      columns: ['id'],
      where: 'album_id = ? AND path = ?',
      whereArgs: [albumId, storedPath],
      limit: 1,
    );
    final values = <String, Object?>{
      'album_id': albumId,
      'source': source,
      'path': storedPath,
      'name': name,
      'size': size,
      'modified': modified,
      'media_kind': kind.name,
    };
    if (existing.isEmpty) {
      await _db.insert('album_items', values);
      return;
    }
    await _db.update(
      'album_items',
      values,
      where: 'id = ?',
      whereArgs: [existing.single['id']],
    );
  }

  Future<void> deleteAlbumItemsExcept(
      int albumId, Set<String> keepPaths) async {
    final rows = await _db.query(
      'album_items',
      columns: ['id', 'path'],
      where: 'album_id = ?',
      whereArgs: [albumId],
    );
    for (final row in rows) {
      if (keepPaths.contains(libraryString(row['path']))) continue;
      await _db.delete(
        'album_items',
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Drops albums of [rootId] whose directory was not seen by a successful
  /// walk. Album items cascade.
  Future<void> deleteAlbumsExcept(int rootId, Set<String> keepPaths) async {
    final rows = await _db.query(
      'albums',
      columns: ['id', 'path'],
      where: 'root_id = ?',
      whereArgs: [rootId],
    );
    for (final row in rows) {
      if (keepPaths.contains(libraryString(row['path']))) continue;
      await _db.delete('albums', where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<List<MusicTrack>> listTracks() async {
    final rows = await _db.query('tracks');
    final tracks = [for (final row in rows) MusicTrack.fromRow(row)];
    tracks.sort((a, b) => naturalCompare(a.title, b.title));
    return tracks;
  }

  Future<MusicTrack?> trackById(int id) async {
    final rows = await _db.query(
      'tracks',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MusicTrack.fromRow(rows.single);
  }

  Future<MusicTrack?> trackByPath(String source, String path) async {
    final rows = await _db.query(
      'tracks',
      where: 'source = ? AND path = ?',
      whereArgs: [source, canonicalPath(path)],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MusicTrack.fromRow(rows.single);
  }

  /// Tracks whose file lives directly in [folderPath], not in a subfolder.
  Future<List<MusicTrack>> tracksInFolder({
    required String source,
    required String folderPath,
  }) async {
    final rows = await _db.query(
      'tracks',
      where: 'source = ? AND folder_path = ?',
      whereArgs: [source, canonicalPath(folderPath)],
    );
    final tracks = [for (final row in rows) MusicTrack.fromRow(row)];
    tracks.sort((a, b) => naturalCompare(a.title, b.title));
    return tracks;
  }

  /// Every track in [folderPath] and its nested folders, for one source.
  ///
  /// A folder's own tracks stay in title order. Child folders follow in
  /// natural name order, depth-first: the folder's tracks, then each child.
  /// Tracks stored under a different source are left out.
  Future<List<MusicTrack>> tracksUnder({
    required String source,
    required String folderPath,
  }) async {
    final root = canonicalPath(folderPath);
    final rows = await _db.query(
      'tracks',
      where: 'source = ?',
      whereArgs: [source],
    );
    final tracks = [
      for (final row in rows)
        if (pathIsInside(root, libraryString(row['folder_path'])))
          MusicTrack.fromRow(row),
    ];
    tracks.sort((a, b) {
      final byFolder = _compareFolderWalk(root, a.folderPath, b.folderPath);
      if (byFolder != 0) return byFolder;
      return naturalCompare(a.title, b.title);
    });
    return tracks;
  }

  /// Direct child folders of [folderPath] that contain at least one indexed
  /// track somewhere underneath.
  Future<List<MusicFolder>> childFolders({
    required String source,
    required String folderPath,
  }) async {
    final parent = canonicalPath(folderPath);
    final rows = await _db.query(
      'tracks',
      columns: ['folder_path'],
      where: 'source = ?',
      whereArgs: [source],
      distinct: true,
    );
    final children = <String>{};
    for (final row in rows) {
      final folder = canonicalPath(libraryString(row['folder_path']));
      final child = _directChild(parent, folder);
      if (child != null) children.add(child);
    }
    final folders = [
      for (final path in children)
        MusicFolder(source: source, path: path, name: pathBaseName(path)),
    ];
    folders.sort((a, b) => naturalCompare(a.name, b.name));
    return folders;
  }

  Future<List<MusicTrack>> tracksByArtist(String artist) async {
    final rows = await _db.query(
      'tracks',
      where: 'artist = ?',
      whereArgs: [artist],
    );
    final tracks = [for (final row in rows) MusicTrack.fromRow(row)];
    tracks.sort((a, b) => naturalCompare(a.title, b.title));
    return tracks;
  }

  /// Album order: track number ascending, missing numbers last, then title.
  Future<List<MusicTrack>> tracksForAlbum({
    required String album,
    required String artist,
  }) async {
    final rows = await _db.query(
      'tracks',
      where: 'album = ? AND artist = ?',
      whereArgs: [album, artist],
    );
    final tracks = [for (final row in rows) MusicTrack.fromRow(row)];
    tracks.sort(_compareAlbumOrder);
    return tracks;
  }

  Future<List<MusicArtistGroup>> artistGroups() async {
    final counts = <String, int>{};
    for (final track in await listTracks()) {
      counts[track.artist] = (counts[track.artist] ?? 0) + 1;
    }
    final groups = [
      for (final entry in counts.entries)
        MusicArtistGroup(artist: entry.key, trackCount: entry.value),
    ];
    groups.sort((a, b) => naturalCompare(a.artist, b.artist));
    return groups;
  }

  Future<List<MusicAlbumGroup>> albumGroups({String? artist}) async {
    final grouped = <String, List<MusicTrack>>{};
    for (final track in await listTracks()) {
      if (artist != null && track.artist != artist) continue;
      final key = '${track.artist}\u0000${track.album}';
      (grouped[key] ??= []).add(track);
    }
    final groups = [
      for (final tracks in grouped.values) _albumGroup(tracks),
    ];
    groups.sort((a, b) {
      final byAlbum = naturalCompare(a.album, b.album);
      if (byAlbum != 0) return byAlbum;
      return naturalCompare(a.artist, b.artist);
    });
    return groups;
  }

  Future<List<MusicTrack>> favorites() async {
    final rows = await _db.query('tracks', where: 'favorite != 0');
    final tracks = [for (final row in rows) MusicTrack.fromRow(row)];
    tracks.sort((a, b) => naturalCompare(a.title, b.title));
    return tracks;
  }

  /// Tracks heard at least once, highest play count first.
  Future<List<MusicTrack>> mostPlayed() async {
    final rows = await _db.query('tracks', where: 'play_count > 0');
    final tracks = [for (final row in rows) MusicTrack.fromRow(row)];
    tracks.sort((a, b) {
      final byCount = b.playCount.compareTo(a.playCount);
      if (byCount != 0) return byCount;
      return naturalCompare(a.title, b.title);
    });
    return tracks;
  }

  /// Case-insensitive contains match on title, artist, and album.
  /// A blank query returns every track.
  Future<List<MusicTrack>> searchTracks(String query) async {
    final needle = query.trim().toLowerCase();
    final tracks = await listTracks();
    if (needle.isEmpty) return tracks;
    return [
      for (final track in tracks)
        if (track.title.toLowerCase().contains(needle) ||
            track.artist.toLowerCase().contains(needle) ||
            track.album.toLowerCase().contains(needle))
          track,
    ];
  }

  /// Inserts or updates a track. An existing row keeps its favorite flag and
  /// play count.
  Future<MusicTrack> upsertTrack(TrackWrite write) async {
    final storedPath = canonicalPath(write.path);
    final existing = await _db.query(
      'tracks',
      columns: ['id'],
      where: 'source = ? AND path = ?',
      whereArgs: [write.source, storedPath],
      limit: 1,
    );
    final values = <String, Object?>{
      'root_id': write.rootId,
      'source': write.source,
      'path': storedPath,
      'folder_path': canonicalPath(write.folderPath),
      'name': write.name,
      'size': write.size,
      'modified': write.modified,
      'title': write.title,
      'artist': write.artist,
      'album': write.album,
      'track_number': write.trackNumber,
      'duration_seconds': write.durationSeconds,
      'codec': write.codec,
      'sample_rate': write.sampleRate,
      'bitrate': write.bitrate,
      'album_art': write.albumArt,
      'metadata_pending': write.metadataPending ? 1 : 0,
    };
    final int id;
    if (existing.isEmpty) {
      values['favorite'] = 0;
      values['play_count'] = 0;
      id = await _db.insert('tracks', values);
    } else {
      id = libraryInt(existing.single['id']);
      await _db.update('tracks', values, where: 'id = ?', whereArgs: [id]);
    }
    return (await trackById(id))!;
  }

  /// Points one track at a cover file that was moved into the cache directory.
  /// Favorite and play count stay as they are.
  Future<void> updateTrackAlbumArt(int id, String albumArt) async {
    await _db.update(
      'tracks',
      {'album_art': albumArt},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteTracksExcept(int rootId, Set<String> keepPaths) async {
    final rows = await _db.query(
      'tracks',
      columns: ['id', 'path'],
      where: 'root_id = ?',
      whereArgs: [rootId],
    );
    for (final row in rows) {
      if (keepPaths.contains(libraryString(row['path']))) continue;
      await _db.delete('tracks', where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  /// Flips the heart flag. Returns the value after the flip.
  Future<bool> toggleFavorite(int trackId) async {
    final track = await trackById(trackId);
    if (track == null) {
      throw ArgumentError.value(trackId, 'trackId', 'track not found');
    }
    final next = !track.favorite;
    await _db.update(
      'tracks',
      {'favorite': next ? 1 : 0},
      where: 'id = ?',
      whereArgs: [trackId],
    );
    return next;
  }

  /// Adds one to the stored play count and returns the new count.
  ///
  /// This does not decide what a play is. Call it only after the listener
  /// has heard at least half of the track during that listen.
  Future<int> incrementPlayCount(int trackId) async {
    final track = await trackById(trackId);
    if (track == null) {
      throw ArgumentError.value(trackId, 'trackId', 'track not found');
    }
    final next = track.playCount + 1;
    await _db.update(
      'tracks',
      {'play_count': next},
      where: 'id = ?',
      whereArgs: [trackId],
    );
    return next;
  }

  Future<Playlist> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    final id = await _db.insert('playlists', {
      'name': trimmed,
      'created_ms': DateTime.now().millisecondsSinceEpoch,
    });
    final rows = await _db.query(
      'playlists',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return Playlist.fromRow(rows.single);
  }

  Future<void> renamePlaylist(int id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    final updated = await _db.update(
      'playlists',
      {'name': trimmed},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw ArgumentError.value(id, 'id', 'playlist not found');
    }
  }

  Future<void> deletePlaylist(int id) async {
    await _db.delete('playlists', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Playlist>> listPlaylists() async {
    final rows =
        await _db.query('playlists', orderBy: 'created_ms ASC, id ASC');
    return [for (final row in rows) Playlist.fromRow(row)];
  }

  /// Appends [trackId] at the end of the playlist.
  Future<PlaylistEntry> addPlaylistEntry(int playlistId, int trackId) async {
    final playlist = await _db.query(
      'playlists',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [playlistId],
      limit: 1,
    );
    if (playlist.isEmpty) {
      throw ArgumentError.value(playlistId, 'playlistId', 'playlist not found');
    }
    final track = await trackById(trackId);
    if (track == null) {
      throw ArgumentError.value(trackId, 'trackId', 'track not found');
    }
    final count = Sqflite.firstIntValue(
          await _db.rawQuery(
            'SELECT COUNT(*) FROM playlist_entries WHERE playlist_id = ?',
            [playlistId],
          ),
        ) ??
        0;
    final id = await _db.insert('playlist_entries', {
      'playlist_id': playlistId,
      'track_id': trackId,
      'position': count,
    });
    return PlaylistEntry(
      id: id,
      playlistId: playlistId,
      trackId: trackId,
      position: count,
    );
  }

  /// Removes one entry and closes the gap in [PlaylistEntry.position].
  Future<void> removePlaylistEntry(int entryId) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'playlist_entries',
        columns: ['playlist_id'],
        where: 'id = ?',
        whereArgs: [entryId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw ArgumentError.value(entryId, 'entryId', 'entry not found');
      }
      final playlistId = libraryInt(rows.single['playlist_id']);
      await txn.delete(
        'playlist_entries',
        where: 'id = ?',
        whereArgs: [entryId],
      );
      await _compactPositions(txn, playlistId);
    });
  }

  /// Moves the entry currently at [fromIndex] so it lands at [toIndex].
  /// Both indexes are 0-based positions in [playlistTracks].
  Future<void> reorderPlaylist(
    int playlistId,
    int fromIndex,
    int toIndex,
  ) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'playlist_entries',
        columns: ['id'],
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
        orderBy: 'position ASC, id ASC',
      );
      if (fromIndex < 0 || fromIndex >= rows.length) {
        throw RangeError.index(fromIndex, rows, 'fromIndex');
      }
      if (toIndex < 0 || toIndex >= rows.length) {
        throw RangeError.index(toIndex, rows, 'toIndex');
      }
      if (fromIndex == toIndex) return;
      final ids = [for (final row in rows) libraryInt(row['id'])];
      final moved = ids.removeAt(fromIndex);
      ids.insert(toIndex, moved);
      for (var i = 0; i < ids.length; i++) {
        await txn.update(
          'playlist_entries',
          {'position': i},
          where: 'id = ?',
          whereArgs: [ids[i]],
        );
      }
    });
  }

  /// Playlist contents in current order.
  Future<List<PlaylistTrack>> playlistTracks(int playlistId) async {
    final rows = await _db.rawQuery(
      '''
SELECT tracks.*,
       playlist_entries.id AS entry_id,
       playlist_entries.playlist_id AS entry_playlist_id,
       playlist_entries.position AS entry_position
FROM playlist_entries
JOIN tracks ON tracks.id = playlist_entries.track_id
WHERE playlist_entries.playlist_id = ?
ORDER BY playlist_entries.position ASC, playlist_entries.id ASC
''',
      [playlistId],
    );
    return [
      for (final row in rows)
        PlaylistTrack(
          entry: PlaylistEntry(
            id: libraryInt(row['entry_id']),
            playlistId: libraryInt(row['entry_playlist_id']),
            trackId: libraryInt(row['id']),
            position: libraryInt(row['entry_position']),
          ),
          track: MusicTrack.fromRow(row),
        ),
    ];
  }

  Future<void> _compactPositions(DatabaseExecutor txn, int playlistId) async {
    final rows = await txn.query(
      'playlist_entries',
      columns: ['id'],
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
      orderBy: 'position ASC, id ASC',
    );
    for (var i = 0; i < rows.length; i++) {
      await txn.update(
        'playlist_entries',
        {'position': i},
        where: 'id = ?',
        whereArgs: [rows[i]['id']],
      );
    }
  }
}

/// Parent folder before its children. Siblings compare by natural name.
int _compareFolderWalk(String root, String a, String b) {
  final left = _relativeSegments(root, a);
  final right = _relativeSegments(root, b);
  final count = left.length < right.length ? left.length : right.length;
  for (var i = 0; i < count; i++) {
    final cmp = naturalCompare(left[i], right[i]);
    if (cmp != 0) return cmp;
  }
  return left.length.compareTo(right.length);
}

List<String> _relativeSegments(String root, String path) {
  final base = canonicalPath(root);
  final child = canonicalPath(path);
  if (child == base) return const [];
  final rest =
      base == '/' ? child.substring(1) : child.substring(base.length + 1);
  if (rest.isEmpty) return const [];
  return rest.split('/');
}

String? _directChild(String parent, String folder) {
  if (parent == '/') {
    if (folder == '/') return null;
    final rest = folder.substring(1);
    final slash = rest.indexOf('/');
    final segment = slash == -1 ? rest : rest.substring(0, slash);
    if (segment.isEmpty) return null;
    return '/$segment';
  }
  final prefix = '$parent/';
  if (!folder.startsWith(prefix)) return null;
  final rest = folder.substring(prefix.length);
  if (rest.isEmpty) return null;
  final slash = rest.indexOf('/');
  final segment = slash == -1 ? rest : rest.substring(0, slash);
  if (segment.isEmpty) return null;
  return '$prefix$segment';
}

MusicAlbumGroup _albumGroup(List<MusicTrack> tracks) {
  MusicTrack? withArt;
  for (final track in tracks) {
    final art = track.albumArt;
    if (art != null && art.isNotEmpty) {
      withArt = track;
      break;
    }
  }
  return MusicAlbumGroup(
    album: tracks.first.album,
    artist: tracks.first.artist,
    trackCount: tracks.length,
    albumArt: withArt?.albumArt,
    artSource: withArt?.source,
    artPath: withArt?.path,
    artSize: withArt?.size,
    artModified: withArt?.modified,
  );
}

int _compareAlbumOrder(MusicTrack a, MusicTrack b) {
  final aNumber = a.trackNumber;
  final bNumber = b.trackNumber;
  if (aNumber == null && bNumber != null) return 1;
  if (aNumber != null && bNumber == null) return -1;
  if (aNumber != null && bNumber != null && aNumber != bNumber) {
    return aNumber.compareTo(bNumber);
  }
  return naturalCompare(a.title, b.title);
}
