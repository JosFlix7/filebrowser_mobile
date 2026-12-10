import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../api/filebrowser_client.dart';
import 'album_art_store.dart';
import 'library_models.dart';
import 'library_repository.dart';
import 'media_scanner.dart';

/// On-device gallery and music index for one signed-in [FileBrowserClient].
///
/// The UI opens it once and keeps it:
///
/// ```dart
/// final library = await MediaLibrary.open(client);
/// await library.addRoot(
///   source: 'mydisk',
///   path: '/Pictures',
///   kind: LibraryKind.gallery,
/// );
/// await library.addRoot(
///   source: 'mydisk',
///   path: '/Music',
///   kind: LibraryKind.music,
/// );
/// final result = await library.start(); // or library.refresh()
/// final albums = await library.repository.listAlbums();
/// final tracks = await library.repository.listTracks();
/// await library.removeRoot(rootId);
/// ```
///
/// [LibraryRepository.incrementPlayCount] stores a play. Call it only after
/// the listener has heard at least half of that track. The repository does
/// not look at the playback position.
///
/// A scan switches [FileBrowserClient.source] to each root and restores the
/// previous value when it finishes. Do not interleave browsing with a scan
/// on the same client; reads of the index are local and do not need it.
class MediaLibrary {
  MediaLibrary({required this.repository, required this.scanner});

  final LibraryRepository repository;
  final MediaScanner scanner;

  /// Opens the library index and the directory that holds saved cover bytes.
  ///
  /// The SQLite file stays at `library/library.db` under the app documents
  /// directory. Cover files default to `album_art` in the temporary
  /// directory, which Android removes with "Clear cache". Covers already
  /// saved under documents `library/album_art` are moved there once, before
  /// any scan.
  ///
  /// Tests pass [databasePath], [albumArtDirectory], and [factoryOverride]
  /// so the call does not touch path_provider. Passing [albumArtDirectory]
  /// skips that move.
  static Future<MediaLibrary> open(
    FileBrowserClient client, {
    String? databasePath,
    Directory? albumArtDirectory,
    DatabaseFactory? factoryOverride,
  }) async {
    final String dbPath;
    final Directory artDirectory;
    // Set only on the real app path. Tests that pass [albumArtDirectory]
    // keep whatever folder they chose and do not relocate files.
    Directory? documentsArt;
    if (databasePath != null && albumArtDirectory != null) {
      dbPath = databasePath;
      artDirectory = albumArtDirectory;
    } else {
      if (databasePath == null) {
        final docs = await getApplicationDocumentsDirectory();
        final root = Directory(p.join(docs.path, 'library'));
        await root.create(recursive: true);
        dbPath = p.join(root.path, 'library.db');
        if (albumArtDirectory == null) {
          documentsArt = Directory(p.join(root.path, 'album_art'));
        }
      } else {
        dbPath = databasePath;
        if (albumArtDirectory == null) {
          final docs = await getApplicationDocumentsDirectory();
          documentsArt = Directory(
            p.join(docs.path, 'library', 'album_art'),
          );
        }
      }
      if (albumArtDirectory != null) {
        artDirectory = albumArtDirectory;
      } else {
        final cache = await getTemporaryDirectory();
        artDirectory = Directory(p.join(cache.path, 'album_art'));
      }
    }
    await artDirectory.create(recursive: true);
    final repository = await LibraryRepository.open(
      path: dbPath,
      factoryOverride: factoryOverride,
    );
    final legacyArt = documentsArt;
    if (legacyArt != null) {
      await relocateDocumentAlbumArt(
        repository: repository,
        from: legacyArt,
        to: artDirectory,
      );
    }
    return MediaLibrary(
      repository: repository,
      scanner: MediaScanner(
        repository: repository,
        api: FileBrowserMediaIndexApi(client),
        albumArt: AlbumArtStore(artDirectory),
      ),
    );
  }

  Future<LibraryRoot> addRoot({
    required String source,
    required String path,
    required LibraryKind kind,
  }) {
    return repository.addRoot(source: source, path: path, kind: kind);
  }

  /// Scans every stored root.
  Future<ScanResult> start() => scanner.start();

  /// Incremental rescan. Pull-to-refresh calls this.
  Future<ScanResult> refresh({LibraryKind? kind, int? rootId}) {
    return scanner.refresh(kind: kind, rootId: rootId);
  }

  /// Removes a chosen folder and the rows indexed from it.
  Future<void> removeRoot(int id) => scanner.removeRoot(id);

  Future<void> close() => repository.close();
}

/// Moves cover files that the index still stores under the documents [from]
/// directory into the cache [to] directory.
///
/// [MediaLibrary.open] calls this once on the real app path, before any scan.
/// An http(s) URL, a file already inside [to], and a path outside [from] stay
/// as they are. A missing source file leaves its row unchanged so the next
/// scan can fetch that cover. When the destination file is already there, it
/// is kept, the old file is deleted, and the row is updated.
Future<void> relocateDocumentAlbumArt({
  required LibraryRepository repository,
  required Directory from,
  required Directory to,
}) async {
  await to.create(recursive: true);
  final fromPath = p.normalize(from.path);
  final toPath = p.normalize(to.path);
  if (p.equals(fromPath, toPath)) return;
  for (final track in await repository.listTracks()) {
    final art = track.albumArt;
    if (art == null || art.isEmpty) continue;
    if (art.startsWith('http://') || art.startsWith('https://')) continue;
    final stored = p.normalize(art);
    if (p.isWithin(toPath, stored)) continue;
    if (!p.isWithin(fromPath, stored)) continue;
    final source = File(stored);
    if (await FileSystemEntity.type(source.path) != FileSystemEntityType.file) {
      continue;
    }
    final destination = File(p.join(to.path, p.basename(stored)));
    final keptExisting = await destination.exists();
    try {
      if (keptExisting) {
        await source.delete();
      } else {
        try {
          await source.rename(destination.path);
        } on FileSystemException {
          await source.copy(destination.path);
          if (await source.exists()) await source.delete();
        }
      }
    } catch (_) {
      if (!keptExisting) continue;
    }
    if (!await destination.exists()) continue;
    await repository.updateTrackAlbumArt(track.id, destination.path);
  }
}
