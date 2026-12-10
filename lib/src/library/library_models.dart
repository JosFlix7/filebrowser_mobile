/// Which library a chosen root feeds.
enum LibraryKind {
  /// Directories that directly contain images or videos become albums.
  gallery,

  /// Audio files under the root become tracks.
  music,
}

/// A row helper shared by the stored models.
int libraryInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw FormatException('Expected an int, got $value');
}

int? libraryIntOrNull(Object? value) {
  if (value == null) return null;
  return libraryInt(value);
}

String libraryString(Object? value) {
  if (value is String) return value;
  throw FormatException('Expected a string, got $value');
}

String? libraryStringOrNull(Object? value) {
  if (value == null) return null;
  return libraryString(value);
}

/// A folder the user chose to index, on one Quantum source.
class LibraryRoot {
  const LibraryRoot({
    required this.id,
    required this.source,
    required this.path,
    required this.kind,
  });

  final int id;

  /// Quantum source name (`source` query parameter).
  final String source;

  /// Source-relative directory, canonical (`/Music`, never a trailing slash).
  final String path;
  final LibraryKind kind;

  factory LibraryRoot.fromRow(Map<String, Object?> row) {
    return LibraryRoot(
      id: libraryInt(row['id']),
      source: libraryString(row['source']),
      path: libraryString(row['path']),
      kind: LibraryKind.values.byName(libraryString(row['kind'])),
    );
  }
}

/// Image or video stored as a direct child of a gallery album.
enum GalleryMediaKind { image, video }

/// One directory that directly contains images or videos.
///
/// Nested folders are separate rows at the same level. [path] `/Pictures`,
/// `/Pictures/folder1`, and `/Pictures/folder1/folder2` are siblings.
/// [coverPath] is the server path of a direct image, or a video when the
/// folder has no image. It is not a downloaded thumbnail.
///
/// [coverSize] and [coverModified] are that file's listing values. Listing
/// albums joins them from `album_items`; they are not their own columns.
/// A preview cache key includes them so a replaced cover downloads again.
class GalleryAlbum {
  const GalleryAlbum({
    required this.id,
    required this.rootId,
    required this.source,
    required this.path,
    required this.name,
    required this.itemCount,
    this.coverPath,
    this.coverSize,
    this.coverModified,
    this.newestModified,
  });

  final int id;
  final int rootId;
  final String source;
  final String path;
  final String name;
  final int itemCount;
  final String? coverPath;
  final int? coverSize;
  final String? coverModified;

  /// Modified time of the newest direct media item, or null when none have a
  /// date. Album order uses this, not [coverModified].
  final String? newestModified;

  factory GalleryAlbum.fromRow(Map<String, Object?> row) {
    return GalleryAlbum(
      id: libraryInt(row['id']),
      rootId: libraryInt(row['root_id']),
      source: libraryString(row['source']),
      path: libraryString(row['path']),
      name: libraryString(row['name']),
      itemCount: libraryInt(row['item_count']),
      coverPath: libraryStringOrNull(row['cover_path']),
      coverSize: libraryIntOrNull(row['cover_size']),
      coverModified: libraryStringOrNull(row['cover_modified']),
      newestModified: libraryStringOrNull(row['newest_modified']),
    );
  }
}

/// One image or video that lives directly inside a [GalleryAlbum].
class GalleryItem {
  const GalleryItem({
    required this.id,
    required this.albumId,
    required this.source,
    required this.path,
    required this.name,
    required this.size,
    required this.kind,
    this.modified,
  });

  final int id;
  final int albumId;
  final String source;
  final String path;
  final String name;
  final int size;

  /// Server modified timestamp, kept verbatim for incremental scans.
  final String? modified;
  final GalleryMediaKind kind;

  factory GalleryItem.fromRow(Map<String, Object?> row) {
    return GalleryItem(
      id: libraryInt(row['id']),
      albumId: libraryInt(row['album_id']),
      source: libraryString(row['source']),
      path: libraryString(row['path']),
      name: libraryString(row['name']),
      size: libraryInt(row['size']),
      modified: libraryStringOrNull(row['modified']),
      kind: GalleryMediaKind.values.byName(libraryString(row['media_kind'])),
    );
  }
}

/// One indexed audio file.
///
/// [title], [artist], and [album] are never empty: a missing tag is the file
/// name. [durationSeconds] is Quantum's duration in seconds. [bitrate] and
/// [sampleRate] are the raw positive integers from the API (typically bits
/// per second and Hz). [albumArt] is an `http(s)` URL or a local file path.
class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.rootId,
    required this.source,
    required this.path,
    required this.folderPath,
    required this.name,
    required this.size,
    required this.title,
    required this.artist,
    required this.album,
    required this.favorite,
    required this.playCount,
    required this.metadataPending,
    this.modified,
    this.trackNumber,
    this.durationSeconds,
    this.codec,
    this.sampleRate,
    this.bitrate,
    this.albumArt,
  });

  final int id;
  final int rootId;
  final String source;
  final String path;

  /// Directory that directly contains this file, not an ancestor.
  final String folderPath;
  final String name;
  final int size;
  final String? modified;
  final String title;
  final String artist;
  final String album;
  final int? trackNumber;
  final int? durationSeconds;
  final String? codec;
  final int? sampleRate;
  final int? bitrate;
  final String? albumArt;
  final bool favorite;
  final int playCount;

  /// True when the last tag fetch failed. The next refresh retries this file
  /// even if its size and modified time are unchanged.
  final bool metadataPending;

  factory MusicTrack.fromRow(Map<String, Object?> row) {
    return MusicTrack(
      id: libraryInt(row['id']),
      rootId: libraryInt(row['root_id']),
      source: libraryString(row['source']),
      path: libraryString(row['path']),
      folderPath: libraryString(row['folder_path']),
      name: libraryString(row['name']),
      size: libraryInt(row['size']),
      modified: libraryStringOrNull(row['modified']),
      title: libraryString(row['title']),
      artist: libraryString(row['artist']),
      album: libraryString(row['album']),
      trackNumber: libraryIntOrNull(row['track_number']),
      durationSeconds: libraryIntOrNull(row['duration_seconds']),
      codec: libraryStringOrNull(row['codec']),
      sampleRate: libraryIntOrNull(row['sample_rate']),
      bitrate: libraryIntOrNull(row['bitrate']),
      albumArt: libraryStringOrNull(row['album_art']),
      favorite: libraryInt(row['favorite']) != 0,
      playCount: libraryInt(row['play_count']),
      metadataPending: libraryInt(row['metadata_pending']) != 0,
    );
  }
}

/// Values written by a scan. Favorite and play count are preserved on update.
class TrackWrite {
  const TrackWrite({
    required this.rootId,
    required this.source,
    required this.path,
    required this.folderPath,
    required this.name,
    required this.size,
    required this.title,
    required this.artist,
    required this.album,
    this.modified,
    this.trackNumber,
    this.durationSeconds,
    this.codec,
    this.sampleRate,
    this.bitrate,
    this.albumArt,
    this.metadataPending = false,
  });

  final int rootId;
  final String source;
  final String path;
  final String folderPath;
  final String name;
  final int size;
  final String? modified;
  final String title;
  final String artist;
  final String album;
  final int? trackNumber;
  final int? durationSeconds;
  final String? codec;
  final int? sampleRate;
  final int? bitrate;
  final String? albumArt;
  final bool metadataPending;
}

/// A direct child folder derived from indexed track locations.
class MusicFolder {
  const MusicFolder({
    required this.source,
    required this.path,
    required this.name,
  });

  final String source;
  final String path;
  final String name;
}

/// Tracks that share an album name and an artist.
///
/// [artSource], [artPath], [artSize], and [artModified] identify the track
/// whose [albumArt] is shown. An http(s) cover uses them as its cache key.
class MusicAlbumGroup {
  const MusicAlbumGroup({
    required this.album,
    required this.artist,
    required this.trackCount,
    this.albumArt,
    this.artSource,
    this.artPath,
    this.artSize,
    this.artModified,
  });

  final String album;
  final String artist;
  final int trackCount;
  final String? albumArt;
  final String? artSource;
  final String? artPath;
  final int? artSize;
  final String? artModified;
}

/// Tracks that share an artist name.
class MusicArtistGroup {
  const MusicArtistGroup({required this.artist, required this.trackCount});

  final String artist;
  final int trackCount;
}

/// A playlist stored on the phone. Entry order is insertion order until the
/// user reorders it.
class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdMs,
  });

  final int id;
  final String name;
  final int createdMs;

  factory Playlist.fromRow(Map<String, Object?> row) {
    return Playlist(
      id: libraryInt(row['id']),
      name: libraryString(row['name']),
      createdMs: libraryInt(row['created_ms']),
    );
  }
}

/// One row in a playlist. [position] is 0-based and contiguous.
class PlaylistEntry {
  const PlaylistEntry({
    required this.id,
    required this.playlistId,
    required this.trackId,
    required this.position,
  });

  final int id;
  final int playlistId;
  final int trackId;
  final int position;
}

/// A playlist row joined to its track, in playlist order.
class PlaylistTrack {
  const PlaylistTrack({required this.entry, required this.track});

  final PlaylistEntry entry;
  final MusicTrack track;
}

/// Outcome of one scan. [issues] are per-directory failures; the scan keeps
/// going and still restores the browser's source.
class ScanResult {
  const ScanResult({
    required this.roots,
    required this.albums,
    required this.tracks,
    required this.skippedUnchanged,
    required this.issues,
  });

  final int roots;
  final int albums;
  final int tracks;
  final int skippedUnchanged;
  final List<ScanIssue> issues;
}

/// A directory that could not be listed or whose tags could not be fetched.
class ScanIssue {
  const ScanIssue({
    required this.source,
    required this.path,
    required this.message,
  });

  final String source;
  final String path;
  final String message;
}
