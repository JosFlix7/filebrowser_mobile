import 'dart:io';

import '../api/filebrowser_client.dart';
import '../api/media_metadata.dart';
import '../api/models.dart';
import 'album_art_store.dart';
import 'gallery_order.dart';
import 'library_models.dart';
import 'library_paths.dart';
import 'library_repository.dart';

/// Listing and tag calls the scanner needs. [FileBrowserClient] is adapted
/// by [FileBrowserMediaIndexApi]; tests supply a fake.
abstract class MediaIndexApi {
  String? get source;

  /// Same contract as [FileBrowserClient.setSource], including null to clear.
  void setSource(String? name);

  Future<FbResource> listDirectory(String path);

  /// Tags for one directory. [source] is the root being scanned.
  Future<FbMediaListing> mediaMetadata(String path, {required String source});
}

/// Adapts [FileBrowserClient] without owning its source. The scanner saves
/// the current source, points the client at each root, and restores it.
class FileBrowserMediaIndexApi implements MediaIndexApi {
  FileBrowserMediaIndexApi(this._client);

  final FileBrowserClient _client;

  @override
  String? get source => _client.source;

  @override
  void setSource(String? name) => _client.setSource(name);

  @override
  Future<FbResource> listDirectory(String path) => _client.listDirectory(path);

  @override
  Future<FbMediaListing> mediaMetadata(
    String path, {
    required String source,
  }) {
    return _client.mediaMetadata(path, source: source);
  }
}

/// Walks chosen roots with [FileBrowserClient.listDirectory] and writes the
/// local index.
///
/// Gallery: a directory is an album only when it directly contains an image
/// or a video. Nested folders are separate albums. An album's items are its
/// direct media children.
///
/// Music: audio files are stored with Quantum `GET /api/media/metadata`
/// tags for that directory. A missing title, artist, or album becomes the
/// file name. Files whose size and modified timestamp are unchanged are not
/// rewritten, unless a previously saved cover file is missing. A null cover
/// means the server had none, so that file is not fetched again just to look
/// for art. An http(s) cover is not a local file; the image cache refills it.
///
/// The client holds one source. Each request is sent with the root's source,
/// and the source from before the scan is restored when the scan finishes,
/// including when a directory fails.
class MediaScanner {
  MediaScanner({
    required LibraryRepository repository,
    required MediaIndexApi api,
    AlbumArtStore? albumArt,
  })  : _repository = repository,
        _api = api,
        _albumArt = albumArt ?? AlbumArtStore(null);

  final LibraryRepository _repository;
  final MediaIndexApi _api;
  final AlbumArtStore _albumArt;

  Future<void> _pending = Future<void>.value();

  /// Scans every stored root.
  Future<ScanResult> start() => refresh();

  /// Incremental scan. Limit it with [kind] or [rootId], or omit both to
  /// rescan everything. Unchanged files are skipped.
  Future<ScanResult> refresh({LibraryKind? kind, int? rootId}) {
    return _serialized(() => _refresh(kind: kind, rootId: rootId));
  }

  /// Drops a root and the albums or tracks indexed from it. Serialized with
  /// scans so a refresh cannot recreate rows mid-delete.
  Future<void> removeRoot(int id) {
    return _serialized(() => _repository.removeRoot(id));
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _pending.then((_) => action());
    _pending = run.then((_) {}, onError: (Object _, StackTrace __) {});
    return run;
  }

  Future<ScanResult> _refresh({LibraryKind? kind, int? rootId}) async {
    final previous = _api.source;
    final stats = _ScanStats();
    try {
      final roots = await _repository.listRoots(kind: kind);
      final selected = [
        for (final root in roots)
          if (rootId == null || root.id == rootId) root,
      ];
      stats.roots = selected.length;
      for (final root in selected) {
        await _scanRoot(root, stats);
      }
    } finally {
      _api.setSource(previous);
    }
    return ScanResult(
      roots: stats.roots,
      albums: stats.albums,
      tracks: stats.tracks,
      skippedUnchanged: stats.skipped,
      issues: List<ScanIssue>.unmodifiable(stats.issues),
    );
  }

  Future<void> _scanRoot(LibraryRoot root, _ScanStats stats) async {
    final seenAlbums = <String>{};
    final seenTracks = <String>{};
    final walkOk = await _walk(
      source: root.source,
      path: root.path,
      visited: <String>{},
      stats: stats,
      onDirectory: (directoryPath, listing) async {
        if (root.kind == LibraryKind.gallery) {
          await _indexGallery(root, directoryPath, listing, seenAlbums, stats);
        } else {
          await _indexMusic(root, directoryPath, listing, seenTracks, stats);
        }
      },
    );
    // A failed listing must not delete rows we could not revisit.
    if (!walkOk) return;
    if (root.kind == LibraryKind.gallery) {
      await _repository.deleteAlbumsExcept(root.id, seenAlbums);
    } else {
      await _repository.deleteTracksExcept(root.id, seenTracks);
    }
  }

  Future<bool> _walk({
    required String source,
    required String path,
    required Set<String> visited,
    required _ScanStats stats,
    required Future<void> Function(String directoryPath, FbResource listing)
        onDirectory,
  }) async {
    final key = canonicalPath(path);
    if (!visited.add(key)) return true;
    final FbResource listing;
    try {
      _api.setSource(source);
      listing = await _api.listDirectory(path);
    } catch (error) {
      stats.issues.add(
        ScanIssue(source: source, path: key, message: error.toString()),
      );
      return false;
    }
    if (!listing.isDir) {
      stats.issues.add(
        ScanIssue(source: source, path: key, message: 'not a directory'),
      );
      return false;
    }
    try {
      await onDirectory(key, listing);
    } catch (error) {
      stats.issues.add(
        ScanIssue(source: source, path: key, message: error.toString()),
      );
      return false;
    }
    var ok = true;
    for (final child in listing.items) {
      if (!child.isDir) continue;
      final childPath =
          child.path.isEmpty ? joinPath(key, child.name) : child.path;
      final childOk = await _walk(
        source: source,
        path: childPath,
        visited: visited,
        stats: stats,
        onDirectory: onDirectory,
      );
      if (!childOk) ok = false;
    }
    return ok;
  }

  Future<void> _indexGallery(
    LibraryRoot root,
    String directoryPath,
    FbResource listing,
    Set<String> seenAlbums,
    _ScanStats stats,
  ) async {
    final media = [
      for (final item in listing.items)
        if (!item.isDir && (item.isImage || item.isVideo)) item,
    ];
    if (media.isEmpty) return;
    seenAlbums.add(directoryPath);
    stats.albums++;
    final album = await _repository.upsertAlbum(
      rootId: root.id,
      source: root.source,
      path: directoryPath,
      name: pathBaseName(directoryPath),
    );
    final keep = <String>{};
    for (final item in media) {
      final filePath = item.path.isEmpty
          ? joinPath(directoryPath, item.name)
          : canonicalPath(item.path);
      keep.add(filePath);
      final existing = await _repository.albumItemByPath(album.id, filePath);
      if (existing != null &&
          existing.size == item.size &&
          existing.modified == item.modified) {
        stats.skipped++;
        continue;
      }
      await _repository.upsertAlbumItem(
        albumId: album.id,
        source: root.source,
        path: filePath,
        name: _fileName(item, filePath),
        size: item.size,
        modified: item.modified,
        kind: item.isImage ? GalleryMediaKind.image : GalleryMediaKind.video,
      );
    }
    await _repository.deleteAlbumItemsExcept(album.id, keep);
    await _repository.updateAlbumSummary(
      album.id,
      itemCount: media.length,
      coverPath: albumCoverPath(media),
    );
  }

  Future<void> _indexMusic(
    LibraryRoot root,
    String directoryPath,
    FbResource listing,
    Set<String> seenTracks,
    _ScanStats stats,
  ) async {
    final audio = [
      for (final item in listing.items)
        if (item.isAudio) item
    ];
    if (audio.isEmpty) return;

    final changed = <FbResource>[];
    final paths = <FbResource, String>{};
    for (final file in audio) {
      final filePath = file.path.isEmpty
          ? joinPath(directoryPath, file.name)
          : canonicalPath(file.path);
      paths[file] = filePath;
      seenTracks.add(filePath);
      stats.tracks++;
      final existing = await _repository.trackByPath(root.source, filePath);
      if (existing != null &&
          existing.size == file.size &&
          existing.modified == file.modified &&
          !existing.metadataPending &&
          await _localCoverPresent(existing.albumArt)) {
        stats.skipped++;
        continue;
      }
      changed.add(file);
    }
    if (changed.isEmpty) return;

    FbMediaListing? tags;
    var fetched = false;
    try {
      _api.setSource(root.source);
      tags = await _api.mediaMetadata(directoryPath, source: root.source);
      fetched = true;
    } catch (error) {
      stats.issues.add(
        ScanIssue(
          source: root.source,
          path: directoryPath,
          message: error.toString(),
        ),
      );
    }

    for (final file in changed) {
      final filePath = paths[file]!;
      final existing = await _repository.trackByPath(root.source, filePath);
      // A failed fetch leaves an existing row untouched, so the size mismatch
      // makes the next refresh try again. A brand-new file is still indexed
      // from its name and marked pending.
      if (!fetched && existing != null) continue;

      final filename = _fileName(file, filePath);
      final meta = fetched ? _metadataFor(file, filePath, tags) : null;
      final art = fetched
          ? await _albumArt.persist(
              meta?.albumArt,
              cacheKey: '${root.source}|$filePath',
              previous: existing?.albumArt,
            )
          : null;
      await _repository.upsertTrack(
        TrackWrite(
          rootId: root.id,
          source: root.source,
          path: filePath,
          folderPath: directoryPath,
          name: filename,
          size: file.size,
          modified: file.modified,
          title: _tagOrFilename(meta?.title, filename),
          artist: _tagOrFilename(meta?.artist, filename),
          album: _tagOrFilename(meta?.album, filename),
          trackNumber: meta?.track,
          durationSeconds: meta?.durationSeconds,
          codec: _codecOrExtension(meta?.codec, filename),
          sampleRate: meta?.sampleRate,
          bitrate: meta?.bitrate,
          albumArt: art,
          metadataPending: !fetched,
        ),
      );
    }
  }
}

class _ScanStats {
  int roots = 0;
  int albums = 0;
  int tracks = 0;
  int skipped = 0;
  final List<ScanIssue> issues = [];
}

/// A null or http(s) cover does not live as a file this scan wrote. A local
/// path is still valid only while that file is on disk. Clearing the app
/// cache removes it, and the next scan must download the cover again.
Future<bool> _localCoverPresent(String? albumArt) async {
  if (albumArt == null || albumArt.isEmpty) return true;
  if (albumArt.startsWith('http://') || albumArt.startsWith('https://')) {
    return true;
  }
  return File(albumArt).exists();
}

String _fileName(FbResource file, String filePath) {
  final name = file.name.trim();
  if (name.isNotEmpty) return name;
  return pathBaseName(filePath);
}

String _tagOrFilename(String? tag, String filename) {
  final trimmed = tag?.trim();
  if (trimmed == null || trimmed.isEmpty) return filename;
  return trimmed;
}

String? _codecOrExtension(String? codec, String filename) {
  final trimmed = codec?.trim();
  if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  final dot = filename.lastIndexOf('.');
  if (dot <= 0 || dot == filename.length - 1) return null;
  return filename.substring(dot + 1).toLowerCase();
}

FbMediaMetadata? _metadataFor(
  FbResource file,
  String filePath,
  FbMediaListing? listing,
) {
  if (listing == null) return null;
  FbMediaEntry? byName;
  for (final entry in listing.items) {
    final entryPath = entry.path;
    if (entryPath != null && canonicalPath(entryPath) == filePath) {
      return entry.metadata;
    }
    if (byName == null && entry.name == file.name) byName = entry;
  }
  return byName?.metadata;
}

/// Stored album cover: the most recently modified direct image, or the most
/// recently modified direct video when the folder has no image.
///
/// Missing and unparseable dates sort as oldest. Equal dates break ties by
/// natural name order. Subfolders are not considered; [media] is one listing.
String? albumCoverPath(List<FbResource> media) {
  final images = <FbResource>[];
  final videos = <FbResource>[];
  for (final item in media) {
    if (item.path.isEmpty) continue;
    if (item.isImage) {
      images.add(item);
    } else if (item.isVideo) {
      videos.add(item);
    }
  }
  final pool = images.isNotEmpty ? images : videos;
  if (pool.isEmpty) return null;
  pool.sort((a, b) {
    final byDate = compareGalleryModified(
      a.modified,
      b.modified,
      newestFirst: true,
    );
    if (byDate != 0) return byDate;
    return naturalCompare(a.name, b.name);
  });
  return canonicalPath(pool.first.path);
}
