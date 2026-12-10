import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:filebrowser_mobile/src/api/filebrowser_client.dart';
import 'package:filebrowser_mobile/src/api/media_metadata.dart';
import 'package:filebrowser_mobile/src/api/models.dart';
import 'package:filebrowser_mobile/src/library/library.dart';
import 'package:filebrowser_mobile/src/library/library_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('album flattening', () {
    test('nested folders are sibling albums of direct children only', () async {
      final api = _FakeApi();
      api.addTree(
        _Node.dir('/Pictures', [
          _Node.file('/Pictures/photo.jpg', size: 100, modified: 't1'),
          _Node.file('/Pictures/notes.txt', size: 10, modified: 't1'),
          _Node.dir('/Pictures/folder1', [
            _Node.file('/Pictures/folder1/a.png', size: 20, modified: 't2'),
            _Node.dir('/Pictures/folder1/folder2', [
              _Node.file(
                '/Pictures/folder1/folder2/clip.mp4',
                size: 30,
                modified: 't3',
              ),
              _Node.file(
                '/Pictures/folder1/folder2/song.mp3',
                size: 40,
                modified: 't3',
              ),
            ]),
          ]),
          _Node.dir('/Pictures/nestedOnly', [
            _Node.dir('/Pictures/nestedOnly/inner', [
              _Node.file(
                '/Pictures/nestedOnly/inner/c.jpg',
                size: 50,
                modified: 't4',
              ),
            ]),
          ]),
          _Node.dir('/Pictures/textOnly', [
            _Node.file('/Pictures/textOnly/readme.txt',
                size: 5, modified: 't5'),
          ]),
        ]),
      );
      final harness = await _open(api);
      api.source = 'browser';
      await harness.repo.addRoot(
        source: 'photos',
        path: '/Pictures/',
        kind: LibraryKind.gallery,
      );

      final result = await harness.scanner.start();
      expect(result.issues, isEmpty);

      final albums = await harness.repo.listAlbums();
      expect(albums.map((album) => album.path).toSet(), {
        '/Pictures',
        '/Pictures/folder1',
        '/Pictures/folder1/folder2',
        '/Pictures/nestedOnly/inner',
      });
      // No parent link: every album is a sibling row.
      expect(albums.map((album) => album.name).toSet(), {
        'Pictures',
        'folder1',
        'folder2',
        'inner',
      });

      Future<List<String>> names(String path) async {
        final album = albums.singleWhere((candidate) => candidate.path == path);
        final items = await harness.repo.albumItems(album.id);
        return items.map((item) => item.name).toList();
      }

      expect(await names('/Pictures'), ['photo.jpg']);
      expect(await names('/Pictures/folder1'), ['a.png']);
      expect(await names('/Pictures/folder1/folder2'), ['clip.mp4']);
      expect(await names('/Pictures/nestedOnly/inner'), ['c.jpg']);

      final pictures = albums.singleWhere((album) => album.path == '/Pictures');
      expect(pictures.itemCount, 1);
      expect(pictures.coverPath, '/Pictures/photo.jpg');
      expect(pictures.coverSize, 100);
      expect(pictures.coverModified, 't1');
      final clipAlbum = albums.singleWhere(
        (album) => album.path == '/Pictures/folder1/folder2',
      );
      final clip = (await harness.repo.albumItems(clipAlbum.id)).single;
      expect(clip.kind, GalleryMediaKind.video);
      expect(clipAlbum.coverSize, clip.size);
      expect(clipAlbum.coverModified, clip.modified);

      // A second pass does not duplicate direct children.
      final again = await harness.scanner.refresh();
      expect(again.issues, isEmpty);
      expect(await harness.repo.albumItems(pictures.id), hasLength(1));

      // The browser source is restored after the scan.
      expect(api.sourcesDuringList, isNotEmpty);
      expect(api.sourcesDuringList, everyElement('photos'));
      expect(api.source, 'browser');
    });

    test(
        'the cover is the newest image and updates when a scan sees a newer one',
        () async {
      final api = _FakeApi();
      api.addTree(
        _Node.dir('/Pictures', [
          _Node.file(
            '/Pictures/aaa.jpg',
            size: 1,
            modified: '2020-01-01T00:00:00Z',
          ),
          _Node.file(
            '/Pictures/zzz.jpg',
            size: 2,
            modified: '2024-01-01T00:00:00Z',
          ),
          _Node.file(
            '/Pictures/clip.mp4',
            size: 3,
            modified: '2026-01-01T00:00:00Z',
          ),
        ]),
      );
      final harness = await _open(api);
      await harness.repo.addRoot(
        source: 'photos',
        path: '/Pictures',
        kind: LibraryKind.gallery,
      );
      await harness.scanner.start();
      expect(
        (await harness.repo.listAlbums()).single.coverPath,
        '/Pictures/zzz.jpg',
      );

      api.directories[canonicalPath('/Pictures')] = _Node.dir('/Pictures', [
        _Node.file(
          '/Pictures/aaa.jpg',
          size: 1,
          modified: '2020-01-01T00:00:00Z',
        ),
        _Node.file(
          '/Pictures/zzz.jpg',
          size: 2,
          modified: '2024-01-01T00:00:00Z',
        ),
        _Node.file(
          '/Pictures/mmm.jpg',
          size: 4,
          modified: '2025-06-01T00:00:00Z',
        ),
        _Node.file(
          '/Pictures/clip.mp4',
          size: 3,
          modified: '2026-01-01T00:00:00Z',
        ),
      ]);
      await harness.scanner.start();
      expect(
        (await harness.repo.listAlbums()).single.coverPath,
        '/Pictures/mmm.jpg',
      );
    });
  });

  group('music tags', () {
    test('missing tags fall back to the filename and a rescan skips unchanged',
        () async {
      final loose = _Node.file(
        '/Music/Loose Song.mp3',
        size: 10,
        modified: '2024-01-01T00:00:00Z',
      );
      final tagged = _Node.file(
        '/Music/Album/tagged.flac',
        size: 20,
        modified: '2024-02-01T00:00:00Z',
      );
      final bare = _Node.file(
        '/Music/Album/bare.mp3',
        size: 30,
        modified: '2024-03-01T00:00:00Z',
      );
      final api = _FakeApi();
      api.addTree(
        _Node.dir('/Music', [
          loose,
          _Node.dir('/Music/Album', [
            tagged,
            bare,
            _Node.file('/Music/Album/photo.jpg', size: 5, modified: 't'),
          ]),
        ]),
      );
      final artBytes = base64Encode(const [1, 2, 3, 4, 5, 6, 7, 8, 9]);
      api.metadata['/Music'] = const FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'Loose Song.mp3',
            metadata: FbMediaMetadata(
              albumArt: 'https://cdn.example/art.jpg',
            ),
          ),
        ],
      );
      api.metadata['/Music/Album'] = FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'tagged.flac',
            metadata: FbMediaMetadata(
              title: 'Real Title',
              artist: 'Real Artist',
              album: 'Real Album',
              track: 2,
              durationSeconds: 200,
              codec: 'flac',
              sampleRate: 96000,
              bitrate: 1200,
              albumArt: artBytes,
            ),
          ),
          const FbMediaEntry(
            name: 'bare.mp3',
            metadata: FbMediaMetadata(albumArt: 'not a picture'),
          ),
        ],
      );

      final harness = await _open(api);
      api.source = null;
      final root = await harness.repo.addRoot(
        source: 'audio',
        path: '/Music',
        kind: LibraryKind.music,
      );
      final first = await harness.scanner.start();
      expect(first.issues, isEmpty);
      expect(api.metadataSources, everyElement('audio'));
      expect(api.metadataCalls, 2);

      final tracks = await harness.repo.listTracks();
      expect(tracks, hasLength(3));
      final looseTrack = tracks.singleWhere(
        (track) => track.name == 'Loose Song.mp3',
      );
      expect(looseTrack.title, 'Loose Song.mp3');
      expect(looseTrack.artist, 'Loose Song.mp3');
      expect(looseTrack.album, 'Loose Song.mp3');
      expect(looseTrack.trackNumber, isNull);
      expect(looseTrack.codec, 'mp3');
      expect(looseTrack.folderPath, '/Music');
      expect(looseTrack.albumArt, 'https://cdn.example/art.jpg');
      expect(looseTrack.favorite, isFalse);
      expect(looseTrack.playCount, 0);

      final taggedTrack = tracks.singleWhere(
        (track) => track.name == 'tagged.flac',
      );
      expect(taggedTrack.title, 'Real Title');
      expect(taggedTrack.artist, 'Real Artist');
      expect(taggedTrack.album, 'Real Album');
      expect(taggedTrack.trackNumber, 2);
      expect(taggedTrack.durationSeconds, 200);
      expect(taggedTrack.sampleRate, 96000);
      expect(taggedTrack.bitrate, 1200);
      expect(taggedTrack.codec, 'flac');
      expect(taggedTrack.folderPath, '/Music/Album');
      expect(taggedTrack.albumArt, isNotNull);
      expect(taggedTrack.albumArt, isNot(startsWith('http')));
      expect(await File(taggedTrack.albumArt!).exists(), isTrue);

      final bareTrack = tracks.singleWhere((track) => track.name == 'bare.mp3');
      expect(bareTrack.title, 'bare.mp3');
      expect(bareTrack.artist, 'bare.mp3');
      expect(bareTrack.album, 'bare.mp3');
      expect(bareTrack.trackNumber, isNull);
      expect(bareTrack.albumArt, isNull);
      expect(bareTrack.codec, 'mp3');

      expect(
        (await harness.repo.childFolders(source: 'audio', folderPath: '/Music'))
            .map((folder) => folder.path),
        ['/Music/Album'],
      );
      expect(
        (await harness.repo.tracksInFolder(
          source: 'audio',
          folderPath: '/Music',
        ))
            .map((track) => track.name),
        ['Loose Song.mp3'],
      );

      // Unchanged size and modified time: do not apply a newer tag payload.
      api.metadata['/Music/Album'] = const FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'tagged.flac',
            metadata: FbMediaMetadata(title: 'Should Not Apply'),
          ),
        ],
      );
      await harness.scanner.refresh();
      expect(api.metadataCalls, 2);
      expect(
        (await harness.repo.trackById(taggedTrack.id))!.title,
        'Real Title',
      );

      expect(await harness.repo.toggleFavorite(taggedTrack.id), isTrue);
      expect(await harness.repo.incrementPlayCount(taggedTrack.id), 1);
      expect(await harness.repo.incrementPlayCount(taggedTrack.id), 2);

      tagged.size = 99;
      api.metadata['/Music/Album'] = FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'tagged.flac',
            metadata: FbMediaMetadata(
              title: 'Renamed',
              artist: 'Real Artist',
              album: 'Real Album',
              track: 2,
              durationSeconds: 200,
              codec: 'flac',
              sampleRate: 96000,
              bitrate: 1200,
              albumArt: artBytes,
            ),
          ),
        ],
      );
      await harness.scanner.refresh();
      expect(api.metadataCalls, 3);
      final updated = (await harness.repo.trackById(taggedTrack.id))!;
      expect(updated.title, 'Renamed');
      expect(updated.size, 99);
      expect(updated.favorite, isTrue);
      expect(updated.playCount, 2);
      expect(api.source, isNull);

      final playlist = await harness.repo.createPlaylist('Keep');
      await harness.repo.addPlaylistEntry(playlist.id, taggedTrack.id);
      await harness.scanner.removeRoot(root.id);
      expect(await harness.repo.listTracks(), isEmpty);
      expect(await harness.repo.listPlaylists(), hasLength(1));
      expect(await harness.repo.playlistTracks(playlist.id), isEmpty);
    });

    test('a metadata failure still indexes the file name', () async {
      final api = _FakeApi()..metadataThrows = true;
      api.addTree(
        _Node.dir('/Music', [
          _Node.file('/Music/only.mp3', size: 8, modified: 't'),
        ]),
      );
      final harness = await _open(api);
      api.source = 'browser';
      await harness.repo.addRoot(
        source: 'audio',
        path: '/Music',
        kind: LibraryKind.music,
      );
      final result = await harness.scanner.start();
      expect(result.issues, isNotEmpty);
      final track = (await harness.repo.listTracks()).single;
      expect(track.title, 'only.mp3');
      expect(track.artist, 'only.mp3');
      expect(track.album, 'only.mp3');
      expect(track.metadataPending, isTrue);
      expect(api.source, 'browser');
    });

    test('a missing local cover is fetched again and a null cover is not',
        () async {
      final api = _FakeApi();
      api.addTree(
        _Node.dir('/Music', [
          _Node.dir('/Music/Local', [
            _Node.file('/Music/Local/song.mp3', size: 10, modified: 't'),
          ]),
          _Node.dir('/Music/Remote', [
            _Node.file('/Music/Remote/song.mp3', size: 11, modified: 't'),
          ]),
          _Node.dir('/Music/None', [
            _Node.file('/Music/None/song.mp3', size: 12, modified: 't'),
          ]),
        ]),
      );
      final artBytes = base64Encode(const [1, 2, 3, 4, 5, 6, 7, 8, 9]);
      api.metadata['/Music/Local'] = FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'song.mp3',
            metadata: FbMediaMetadata(albumArt: artBytes),
          ),
        ],
      );
      api.metadata['/Music/Remote'] = const FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'song.mp3',
            metadata: FbMediaMetadata(
              albumArt: 'https://cdn.example/art.jpg',
            ),
          ),
        ],
      );
      api.metadata['/Music/None'] = const FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'song.mp3',
            metadata: FbMediaMetadata(),
          ),
        ],
      );

      final harness = await _open(api);
      await harness.repo.addRoot(
        source: 'audio',
        path: '/Music',
        kind: LibraryKind.music,
      );
      await harness.scanner.start();
      expect(api.metadataCalls, 3);

      final local = (await harness.repo.listTracks()).singleWhere(
        (track) => track.folderPath == '/Music/Local',
      );
      expect(local.albumArt, isNotNull);
      expect(local.albumArt, isNot(startsWith('http')));
      await File(local.albumArt!).delete();
      expect(await File(local.albumArt!).exists(), isFalse);

      api.metadata['/Music/Local'] = FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'song.mp3',
            metadata: FbMediaMetadata(title: 'Changed', albumArt: artBytes),
          ),
        ],
      );
      api.metadata['/Music/Remote'] = const FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'song.mp3',
            metadata: FbMediaMetadata(
              title: 'Changed',
              albumArt: 'https://cdn.example/art.jpg',
            ),
          ),
        ],
      );
      api.metadata['/Music/None'] = const FbMediaListing(
        items: [
          FbMediaEntry(
            name: 'song.mp3',
            metadata: FbMediaMetadata(title: 'Changed'),
          ),
        ],
      );

      await harness.scanner.refresh();
      expect(api.metadataCalls, 4);

      final tracks = await harness.repo.listTracks();
      MusicTrack inFolder(String folder) =>
          tracks.singleWhere((track) => track.folderPath == folder);
      final refreshed = inFolder('/Music/Local');
      expect(refreshed.title, 'Changed');
      expect(refreshed.albumArt, isNotNull);
      expect(await File(refreshed.albumArt!).exists(), isTrue);
      expect(inFolder('/Music/Remote').title, 'song.mp3');
      expect(inFolder('/Music/Remote').albumArt, 'https://cdn.example/art.jpg');
      expect(inFolder('/Music/None').title, 'song.mp3');
      expect(inFolder('/Music/None').albumArt, isNull);

      await harness.scanner.refresh();
      expect(api.metadataCalls, 4);
    });
  });

  group('playlists, favorites, and play count', () {
    test('entries stay in insertion order and can be reordered', () async {
      final repo = await _repo();
      final root = await repo.addRoot(
        source: 'audio',
        path: '/Music',
        kind: LibraryKind.music,
      );
      final a = await repo.upsertTrack(_track(root.id, 'a.mp3', 'A'));
      final b = await repo.upsertTrack(_track(root.id, 'b.mp3', 'B'));
      final c = await repo.upsertTrack(_track(root.id, 'c.mp3', 'C'));
      final playlist = await repo.createPlaylist('Road');
      final entryA = await repo.addPlaylistEntry(playlist.id, a.id);
      final entryB = await repo.addPlaylistEntry(playlist.id, b.id);
      final entryC = await repo.addPlaylistEntry(playlist.id, c.id);
      expect(entryA.position, 0);
      expect(entryB.position, 1);
      expect(entryC.position, 2);

      expect(
        (await repo.playlistTracks(playlist.id)).map((row) => row.track.title),
        ['A', 'B', 'C'],
      );
      await repo.reorderPlaylist(playlist.id, 0, 2);
      expect(
        (await repo.playlistTracks(playlist.id)).map((row) => row.track.title),
        ['B', 'C', 'A'],
      );
      await repo.removePlaylistEntry(entryB.id);
      final remaining = await repo.playlistTracks(playlist.id);
      expect(remaining.map((row) => row.track.title), ['C', 'A']);
      expect(remaining.map((row) => row.entry.position), [0, 1]);
    });

    test('favorite toggles and play count only moves when asked', () async {
      final repo = await _repo();
      final root = await repo.addRoot(
        source: 'audio',
        path: '/Music',
        kind: LibraryKind.music,
      );
      final a = await repo.upsertTrack(_track(root.id, 'a.mp3', 'A'));
      final b = await repo.upsertTrack(_track(root.id, 'b.mp3', 'B'));
      final c = await repo.upsertTrack(_track(root.id, 'c.mp3', 'C'));
      expect(a.favorite, isFalse);
      expect(a.playCount, 0);

      expect(await repo.toggleFavorite(a.id), isTrue);
      expect(await repo.toggleFavorite(a.id), isFalse);
      expect(await repo.toggleFavorite(a.id), isTrue);
      expect((await repo.favorites()).map((track) => track.id), [a.id]);

      expect(await repo.incrementPlayCount(a.id), 1);
      expect(await repo.incrementPlayCount(a.id), 2);
      expect(await repo.incrementPlayCount(b.id), 1);
      expect((await repo.trackById(c.id))!.playCount, 0);
      expect(
        (await repo.mostPlayed()).map((track) => track.title),
        ['A', 'B'],
      );
    });
  });

  test('album art store keeps urls and writes bytes', () async {
    final dir = await Directory.systemTemp.createTemp('fb_art_unit_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = AlbumArtStore(dir);
    expect(
      await store.persist('https://cdn.example/a.jpg', cacheKey: 'u'),
      'https://cdn.example/a.jpg',
    );
    final written = await store.persist(
      Uint8List.fromList(const [9, 9, 9, 9]),
      cacheKey: 'bytes',
    );
    expect(written, isNotNull);
    expect(await File(written!).exists(), isTrue);
    final fromList = await store.persist(
      const [1, 2, 3, 4, 5, 6, 7, 8],
      cacheKey: 'list',
    );
    expect(fromList, isNotNull);
    expect(await File(fromList!).readAsBytes(), [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(await store.persist('not a picture', cacheKey: 'bad'), isNull);
    expect(
      await store.persist(null, cacheKey: 'bytes', previous: written),
      isNull,
    );
    expect(await File(written).exists(), isFalse);
  });

  test('MediaLibrary.open adds and removes a root', () async {
    final dir = await Directory.systemTemp.createTemp('fb_library_');
    final client = FileBrowserClient(baseUrl: 'https://example.invalid')
      ..setSource('browser');
    final library = await MediaLibrary.open(
      client,
      databasePath: p.join(dir.path, 'library.db'),
      albumArtDirectory: Directory(p.join(dir.path, 'art')),
      factoryOverride: databaseFactoryFfi,
    );
    addTearDown(() async {
      await library.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final root = await library.addRoot(
      source: 'disk',
      path: '/Pictures/',
      kind: LibraryKind.gallery,
    );
    expect(root.path, '/Pictures');
    expect((await library.repository.listRoots()).single.id, root.id);
    await library.removeRoot(root.id);
    expect(await library.repository.listRoots(), isEmpty);
    expect(client.source, 'browser');
  });

  test('document album art moves into the cache directory at open', () async {
    final repo = await _repo();
    final root = await repo.addRoot(
      source: 'audio',
      path: '/Music',
      kind: LibraryKind.music,
    );
    final docs = await Directory.systemTemp.createTemp('fb_docs_art_');
    final cache = await Directory.systemTemp.createTemp('fb_cache_art_');
    final elsewhere = await Directory.systemTemp.createTemp('fb_other_art_');
    addTearDown(() async {
      for (final dir in [docs, cache, elsewhere]) {
        if (await dir.exists()) await dir.delete(recursive: true);
      }
    });

    final legacy = File(p.join(docs.path, 'moved.img'));
    await legacy.writeAsBytes(const [1, 2, 3, 4, 5, 6, 7, 8]);
    final already = File(p.join(cache.path, 'stay.img'));
    await already.writeAsBytes(const [9, 9, 9, 9]);
    final clashSource = File(p.join(docs.path, 'clash.img'));
    await clashSource.writeAsBytes(const [1, 1, 1, 1]);
    final clashDest = File(p.join(cache.path, 'clash.img'));
    await clashDest.writeAsBytes(const [8, 8, 8, 8]);
    final outside = File(p.join(elsewhere.path, 'outside.img'));
    await outside.writeAsBytes(const [4, 4, 4, 4]);
    final missingPath = p.join(docs.path, 'gone.img');

    Future<MusicTrack> add(String name, String? art) {
      return repo.upsertTrack(
        TrackWrite(
          rootId: root.id,
          source: 'audio',
          path: '/Music/$name',
          folderPath: '/Music',
          name: name,
          size: 1,
          title: name,
          artist: name,
          album: 'Album',
          albumArt: art,
        ),
      );
    }

    final moved = await add('moved.mp3', legacy.path);
    final url = await add('url.mp3', 'https://cdn.example/a.jpg');
    final kept = await add('kept.mp3', already.path);
    final clash = await add('clash.mp3', clashSource.path);
    final gone = await add('gone.mp3', missingPath);
    final other = await add('other.mp3', outside.path);
    final none = await add('none.mp3', null);
    expect(await repo.toggleFavorite(moved.id), isTrue);

    await relocateDocumentAlbumArt(repository: repo, from: docs, to: cache);

    final afterMove = (await repo.trackById(moved.id))!;
    expect(
        p.isWithin(p.normalize(cache.path), p.normalize(afterMove.albumArt!)),
        isTrue);
    expect(p.basename(afterMove.albumArt!), 'moved.img');
    expect(await File(afterMove.albumArt!).readAsBytes(),
        [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(await legacy.exists(), isFalse);
    expect(afterMove.favorite, isTrue);

    expect(
        (await repo.trackById(url.id))!.albumArt, 'https://cdn.example/a.jpg');
    expect((await repo.trackById(kept.id))!.albumArt, already.path);
    expect(await already.readAsBytes(), [9, 9, 9, 9]);

    final afterClash = (await repo.trackById(clash.id))!;
    expect(p.basename(afterClash.albumArt!), 'clash.img');
    expect(
        p.isWithin(p.normalize(cache.path), p.normalize(afterClash.albumArt!)),
        isTrue);
    expect(await File(afterClash.albumArt!).readAsBytes(), [8, 8, 8, 8]);
    expect(await clashSource.exists(), isFalse);

    expect((await repo.trackById(gone.id))!.albumArt, missingPath);
    expect((await repo.trackById(other.id))!.albumArt, outside.path);
    expect(await outside.readAsBytes(), [4, 4, 4, 4]);
    expect((await repo.trackById(none.id))!.albumArt, isNull);
  });

  group('gallery dates and folder queues', () {
    test('an album sorts by its newest direct item, not the cover', () async {
      final repo = await _repo();
      final root = await repo.addRoot(
        source: 'disk',
        path: '/Pictures',
        kind: LibraryKind.gallery,
      );
      final album = await repo.upsertAlbum(
        rootId: root.id,
        source: 'disk',
        path: '/Pictures/Trip',
        name: 'Trip',
      );
      await repo.upsertAlbumItem(
        albumId: album.id,
        source: 'disk',
        path: '/Pictures/Trip/cover.jpg',
        name: 'cover.jpg',
        size: 10,
        modified: '2020-01-01T00:00:00Z',
        kind: GalleryMediaKind.image,
      );
      await repo.upsertAlbumItem(
        albumId: album.id,
        source: 'disk',
        path: '/Pictures/Trip/new.jpg',
        name: 'new.jpg',
        size: 12,
        modified: '2024-06-01T00:00:00Z',
        kind: GalleryMediaKind.image,
      );
      await repo.upsertAlbumItem(
        albumId: album.id,
        source: 'disk',
        path: '/Pictures/Trip/nodate.jpg',
        name: 'nodate.jpg',
        size: 1,
        modified: null,
        kind: GalleryMediaKind.image,
      );
      await repo.updateAlbumSummary(
        album.id,
        itemCount: 3,
        coverPath: '/Pictures/Trip/cover.jpg',
      );
      final listed = (await repo.listAlbums()).single;
      expect(listed.coverModified, '2020-01-01T00:00:00Z');
      expect(listed.newestModified, '2024-06-01T00:00:00Z');
    });

    test('tracksUnder walks folders then titles and stays under that folder',
        () async {
      final repo = await _repo();
      final root = await repo.addRoot(
        source: 'disk',
        path: '/Music',
        kind: LibraryKind.music,
      );
      Future<void> add(String folder, String title) {
        return repo.upsertTrack(
          TrackWrite(
            rootId: root.id,
            source: 'disk',
            path: '$folder/$title.mp3',
            folderPath: folder,
            name: '$title.mp3',
            size: 1,
            title: title,
            artist: 'A',
            album: 'B',
          ),
        );
      }

      await add('/Music', 'rootSong');
      await add('/Music/B', 'zeta');
      await add('/Music/A', 'song10');
      await add('/Music/A', 'song2');
      await add('/Music/A/Nested', 'nested');
      await add('/Other', 'nope');

      final tracks = await repo.tracksUnder(
        source: 'disk',
        folderPath: '/Music',
      );
      expect(
        tracks.map((track) => track.title).toList(),
        ['rootSong', 'song2', 'song10', 'nested', 'zeta'],
      );
      final underA = await repo.tracksUnder(
        source: 'disk',
        folderPath: '/Music/A',
      );
      expect(
        underA.map((track) => track.title).toList(),
        ['song2', 'song10', 'nested'],
      );
    });
  });
}

Future<LibraryRepository> _repo() async {
  final repo = await LibraryRepository.open(
    path: inMemoryDatabasePath,
    factoryOverride: databaseFactoryFfi,
  );
  addTearDown(repo.close);
  return repo;
}

Future<({LibraryRepository repo, MediaScanner scanner, Directory art})> _open(
  _FakeApi api,
) async {
  final art = await Directory.systemTemp.createTemp('fb_album_art_');
  final repo = await LibraryRepository.open(
    path: inMemoryDatabasePath,
    factoryOverride: databaseFactoryFfi,
  );
  addTearDown(() async {
    await repo.close();
    if (await art.exists()) await art.delete(recursive: true);
  });
  return (
    repo: repo,
    scanner: MediaScanner(
      repository: repo,
      api: api,
      albumArt: AlbumArtStore(art),
    ),
    art: art,
  );
}

TrackWrite _track(int rootId, String name, String title) {
  return TrackWrite(
    rootId: rootId,
    source: 'audio',
    path: '/Music/$name',
    folderPath: '/Music',
    name: name,
    size: 1,
    title: title,
    artist: title,
    album: 'Album',
  );
}

class _FakeApi implements MediaIndexApi {
  final Map<String, _Node> directories = {};
  final Map<String, FbMediaListing> metadata = {};
  final List<String?> sourcesDuringList = [];
  final List<String> metadataSources = [];

  @override
  String? source;

  int metadataCalls = 0;
  bool metadataThrows = false;

  void addTree(_Node root) {
    void walk(_Node node) {
      if (!node.isDir) return;
      directories[canonicalPath(node.path)] = node;
      for (final child in node.children!) {
        walk(child);
      }
    }

    walk(root);
  }

  @override
  void setSource(String? name) => source = name;

  @override
  Future<FbResource> listDirectory(String path) async {
    sourcesDuringList.add(source);
    final dir = directories[canonicalPath(path)];
    if (dir == null) throw StateError('no listing for $path');
    return dir.toListing();
  }

  @override
  Future<FbMediaListing> mediaMetadata(
    String path, {
    required String source,
  }) async {
    metadataCalls++;
    metadataSources.add(source);
    if (metadataThrows) throw StateError('metadata down');
    return metadata[canonicalPath(path)] ?? const FbMediaListing();
  }
}

class _Node {
  _Node.dir(this.path, this.children) : size = 0;
  _Node.file(this.path, {this.size = 1, this.modified}) : children = null;

  final String path;
  final List<_Node>? children;
  int size;
  String? modified;

  bool get isDir => children != null;

  String get name => pathBaseName(path);

  FbResource toListing() {
    return FbResource(
      path: path,
      name: name,
      size: 0,
      isDir: true,
      items: [
        for (final child in children!)
          FbResource(
            path: child.path,
            name: child.name,
            size: child.isDir ? 0 : child.size,
            isDir: child.isDir,
            modified: child.modified,
          ),
      ],
    );
  }
}
