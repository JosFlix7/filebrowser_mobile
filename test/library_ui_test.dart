import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:filebrowser_mobile/src/api/filebrowser_client.dart';
import 'package:filebrowser_mobile/src/api/models.dart';
import 'package:filebrowser_mobile/src/auth/auth_controller.dart';
import 'package:filebrowser_mobile/src/data/preferences_store.dart';
import 'package:filebrowser_mobile/src/library/library.dart';
import 'package:filebrowser_mobile/src/playback/playback_controller.dart';
import 'package:filebrowser_mobile/src/playback/playback_transport.dart';
import 'package:filebrowser_mobile/src/playback/queue_origin.dart';
import 'package:filebrowser_mobile/src/ui/gallery/gallery_screen.dart';
import 'package:filebrowser_mobile/src/ui/home_shell.dart';
import 'package:filebrowser_mobile/src/ui/library_controller.dart';
import 'package:filebrowser_mobile/src/ui/music/music_collections.dart';
import 'package:filebrowser_mobile/src/ui/music/music_routes.dart';
import 'package:filebrowser_mobile/src/ui/music/music_screen.dart';
import 'package:filebrowser_mobile/src/ui/music/music_sections.dart';
import 'package:filebrowser_mobile/src/ui/playback/now_playing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory dir;
  late LibraryRepository repository;
  late LibraryController library;
  late PreferencesStore prefs;
  late AuthController auth;
  late PlaybackController playback;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await PreferencesStore.create();
    auth = _QuietAuth(prefs);
    dir = await Directory.systemTemp.createTemp('fb_library_ui');
    repository = await LibraryRepository.open(
      path: p.join(dir.path, 'library.db'),
      factoryOverride: databaseFactoryFfiNoIsolate,
    );
    library = LibraryController(repository: repository);
    await library.reload();
    playback = PlaybackController(auth: auth, library: library);
  });

  tearDown(() async {
    playback.dispose();
    await library.close();
    library.dispose();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesStore>.value(value: prefs),
          ChangeNotifierProvider<AuthController>.value(value: auth),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlaybackController>.value(value: playback),
        ],
        child: l10nWrap(child),
      ),
    );
  }

  testWidgets('gallery and music stay empty until a root exists',
      (tester) async {
    await pump(tester, const GalleryScreen());
    expect(find.text('No albums yet'), findsOneWidget);
    expect(find.text('Add folders'), findsOneWidget);

    await pump(tester, const MusicScreen());
    expect(find.text('No music yet'), findsOneWidget);
    expect(find.text('Add folders'), findsOneWidget);
  });

  testWidgets('gallery opens an album of its direct items', (tester) async {
    await tester.runAsync(() async {
      final root = await repository.addRoot(
        source: 'disk',
        path: '/Pictures',
        kind: LibraryKind.gallery,
      );
      final album = await repository.upsertAlbum(
        rootId: root.id,
        source: 'disk',
        path: '/Pictures/Vacation',
        name: 'Vacation',
      );
      await repository.upsertAlbumItem(
        albumId: album.id,
        source: 'disk',
        path: '/Pictures/Vacation/beach.jpg',
        name: 'beach.jpg',
        size: 10,
        modified: null,
        kind: GalleryMediaKind.image,
      );
      await repository.updateAlbumSummary(
        album.id,
        itemCount: 1,
        coverPath: null,
      );
      await library.reload();
      await library.ensureGalleryAlbums();
    });

    await pump(tester, const GalleryScreen());
    await tester.pump();
    expect(find.text('Vacation'), findsOneWidget);
    expect(find.text('1 item'), findsOneWidget);

    await tester.tap(find.text('Vacation'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('Vacation'), findsWidgets);
    expect(find.text('This folder is empty'), findsNothing);
  });

  testWidgets('music home lists every section once a root exists',
      (tester) async {
    await tester.runAsync(() async {
      await repository.addRoot(
        source: 'disk',
        path: '/Music',
        kind: LibraryKind.music,
      );
      await library.reload();
    });

    await pump(tester, const MusicScreen());
    await tester.pump();
    expect(find.text('All songs'), findsOneWidget);
    expect(find.text('Folder structure'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Artists'), findsOneWidget);
    expect(find.text('Playlists'), findsOneWidget);
    expect(find.text('Most played'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
  });

  testWidgets('most played row shows the play count under the duration',
      (tester) async {
    await tester.runAsync(() async {
      final root = await repository.addRoot(
        source: 'disk',
        path: '/Music',
        kind: LibraryKind.music,
      );
      final track = await repository.upsertTrack(
        TrackWrite(
          rootId: root.id,
          source: 'disk',
          path: '/Music/yellow.mp3',
          folderPath: '/Music',
          name: 'yellow.mp3',
          size: 10,
          title: 'Yellow',
          artist: 'Coldplay',
          album: 'Parachutes',
          durationSeconds: 183,
        ),
      );
      expect(await repository.incrementPlayCount(track.id), 1);
      expect(await repository.incrementPlayCount(track.id), 2);
      expect(await repository.incrementPlayCount(track.id), 3);
    });

    await pump(tester, const MostPlayedScreen());
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(find.text('Yellow'), findsOneWidget);
    expect(find.text('3:03'), findsOneWidget);
    expect(find.text('3 plays'), findsOneWidget);
    final duration = tester.getRect(find.text('3:03'));
    final count = tester.getRect(find.text('3 plays'));
    expect(count.top, greaterThan(duration.top));
    expect(count.right, closeTo(duration.right, 1));

    await pump(tester, const AllSongsScreen());
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('Yellow'), findsOneWidget);
    expect(find.text('3:03'), findsOneWidget);
    expect(find.text('3 plays'), findsNothing);
  });

  test('each queue origin rebuilds the list that produced it', () {
    expect(screenForOrigin(const AllSongsOrigin()), isA<AllSongsScreen>());
    expect(screenForOrigin(const AlbumsOrigin()), isA<AlbumGridScreen>());
    expect(screenForOrigin(const ArtistsOrigin()), isA<ArtistListScreen>());
    expect(screenForOrigin(const MostPlayedOrigin()), isA<MostPlayedScreen>());
    expect(screenForOrigin(const FavoritesOrigin()), isA<FavoritesScreen>());
    expect(
      screenForOrigin(const FolderOrigin(source: 'disk', path: '/Music')),
      isA<FolderSongsScreen>(),
    );
    expect(screenForOrigin(const FoldersOrigin()), isA<RootSongsScreen>());
    expect(
      screenForOrigin(
          const AlbumOrigin(album: 'Parachutes', artist: 'Coldplay')),
      isA<AlbumTracksScreen>(),
    );
    expect(
      screenForOrigin(const ArtistOrigin('Coldplay')),
      isA<ArtistDetailScreen>(),
    );
    expect(
      screenForOrigin(const PlaylistOrigin(id: 3, name: 'Road')),
      isA<PlaylistTracksScreen>(),
    );
    expect(screenForOrigin(const PlaylistsOrigin()), isA<PlaylistListScreen>());
    expect(
      screenForOrigin(const SearchOrigin('yellow')),
      isA<MusicSearchScreen>(),
    );

    final folder = screenForOrigin(
      const FolderOrigin(source: 'disk', path: '/Music'),
    ) as FolderSongsScreen;
    expect(folder.source, 'disk');
    expect(folder.path, '/Music');

    final roots = screenForOrigin(
      const FoldersOrigin([FolderRoot(source: 'disk', path: '/Music')]),
    ) as RootSongsScreen;
    expect(roots.roots.single.source, 'disk');
    expect(roots.roots.single.path, '/Music');

    final album = screenForOrigin(
      const AlbumOrigin(album: 'Parachutes', artist: 'Coldplay'),
    ) as AlbumTracksScreen;
    expect(album.album, 'Parachutes');
    expect(album.artist, 'Coldplay');
  });

  testWidgets('mini player fills the slot only while a queue exists',
      (tester) async {
    final client = FileBrowserClient(baseUrl: 'https://example.com')
      ..adoptToken('tok')
      ..setSource('disk');
    final signedIn = _QuietAuth(
      await PreferencesStore.create(),
      client: client,
    );
    final transport = _FakeTransport();
    addTearDown(transport.close);
    final player = PlaybackController(
      auth: signedIn,
      library: library,
      transport: transport,
    );
    addTearDown(player.dispose);

    Future<void> host({required bool actions, bool visible = true}) {
      return tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthController>.value(value: signedIn),
            ChangeNotifierProvider<LibraryController>.value(value: library),
            ChangeNotifierProvider<PlaybackController>.value(value: player),
          ],
          child: l10nWrap(
            Scaffold(
              body: const SizedBox.shrink(),
              bottomNavigationBar: MiniPlayerSlot(
                visible: visible,
                showRouteActions: actions,
                onOpenNowPlaying: () {},
                onBackToList: () {},
                onMusicHome: () {},
                onSearch: () {},
              ),
            ),
          ),
        ),
      );
    }

    await host(actions: false);
    expect(tester.getSize(find.byType(MiniPlayerSlot)).height, 0);

    await player.playTracks(
      [
        _track(id: 1, title: 'Yellow'),
        _track(id: 2, title: 'Sparks', path: '/Music/sparks.mp3'),
      ],
      origin: const AllSongsOrigin(),
    );
    await host(actions: false);
    await tester.pump();
    expect(find.text('Yellow'), findsOneWidget);
    expect(tester.getSize(find.byType(MiniPlayerSlot)).height, greaterThan(0));

    await host(actions: true);
    expect(find.text('Yellow'), findsNothing);
    expect(find.byTooltip('Back to list'), findsOneWidget);
    expect(find.byTooltip('Music home'), findsOneWidget);
    expect(find.byTooltip('Search library'), findsOneWidget);

    await host(actions: false, visible: false);
    expect(tester.getSize(find.byType(MiniPlayerSlot)).height, 0);
    expect(find.text('Yellow'), findsNothing);

    await host(actions: false, visible: true);
    expect(find.text('Yellow'), findsOneWidget);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthController>.value(value: signedIn),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlaybackController>.value(value: player),
        ],
        child: l10nWrap(const NowPlayingScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(Duration.zero);
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('44.1 kHz 320 kbps mp3'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('gallery is two columns, newest first, and keeps that order',
      (tester) async {
    await tester.runAsync(() async {
      final root = await repository.addRoot(
        source: 'disk',
        path: '/Pictures',
        kind: LibraryKind.gallery,
      );
      Future<void> album(String name, String? modified) async {
        final stored = await repository.upsertAlbum(
          rootId: root.id,
          source: 'disk',
          path: '/Pictures/$name',
          name: name,
        );
        await repository.upsertAlbumItem(
          albumId: stored.id,
          source: 'disk',
          path: '/Pictures/$name/a.jpg',
          name: 'a.jpg',
          size: 8,
          modified: modified,
          kind: GalleryMediaKind.image,
        );
        await repository.updateAlbumSummary(
          stored.id,
          itemCount: 1,
          coverPath: null,
        );
      }

      await album('Older', '2020-01-01T00:00:00Z');
      await album('Newer', '2024-01-01T00:00:00Z');
      await album('Undated', null);
      await library.reload();
      await library.ensureGalleryAlbums();
    });

    await pump(tester, const GalleryScreen());
    await tester.pump();
    final delegate = tester.widget<GridView>(find.byType(GridView)).gridDelegate
        as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
    expect(_place(tester, 'Newer'), lessThan(_place(tester, 'Older')));
    expect(_place(tester, 'Older'), lessThan(_place(tester, 'Undated')));

    await tester.tap(find.byTooltip('Newest first'));
    await tester.pumpAndSettle();
    expect(prefs.galleryNewestFirst, isFalse);
    expect(_place(tester, 'Older'), lessThan(_place(tester, 'Newer')));
    expect(_place(tester, 'Newer'), lessThan(_place(tester, 'Undated')));
  });

  testWidgets('an open album stays three columns and uses the same order',
      (tester) async {
    await tester.runAsync(() async {
      final root = await repository.addRoot(
        source: 'disk',
        path: '/Pictures',
        kind: LibraryKind.gallery,
      );
      final album = await repository.upsertAlbum(
        rootId: root.id,
        source: 'disk',
        path: '/Pictures/Trip',
        name: 'Trip',
      );
      Future<void> item(String name, String? modified) {
        return repository.upsertAlbumItem(
          albumId: album.id,
          source: 'disk',
          path: '/Pictures/Trip/$name',
          name: name,
          size: 8,
          modified: modified,
          kind: GalleryMediaKind.image,
        );
      }

      await item('old.jpg', '2020-01-01T00:00:00Z');
      await item('new.jpg', '2024-01-01T00:00:00Z');
      await item('nodate.jpg', null);
      await repository.updateAlbumSummary(
        album.id,
        itemCount: 3,
        coverPath: null,
      );
      await library.reload();
      await library.ensureGalleryAlbums();
    });

    final client = FileBrowserClient(baseUrl: 'https://example.com')
      ..adoptToken('tok')
      ..setSource('disk');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesStore>.value(value: prefs),
          ChangeNotifierProvider<AuthController>.value(
            value: _QuietAuth(prefs, client: client),
          ),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlaybackController>.value(value: playback),
        ],
        child: l10nWrap(const GalleryScreen()),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Trip'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    final counts = [
      for (final grid in tester.widgetList<GridView>(find.byType(GridView)))
        (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
    ];
    expect(counts, contains(3));
    final keys = _cacheKeysInOrder(tester);
    expect(keys.first, contains('new.jpg'));
    expect(keys[1], contains('old.jpg'));
    expect(keys.last, contains('nodate.jpg'));
  });

  testWidgets('indexing replaces the empty gallery until the scan finishes',
      (tester) async {
    library.debugApplyScan(
      busy: true,
      kind: LibraryKind.gallery,
      path: '/Pictures/Vacation',
    );
    await pump(tester, const GalleryScreen());
    expect(find.text('Indexing Vacation'), findsOneWidget);
    expect(find.text('Add folders'), findsNothing);
    expect(find.text('No albums yet'), findsNothing);

    library.debugApplyScan(
      busy: false,
      kind: LibraryKind.gallery,
      error: 'disk offline',
    );
    await tester.pump();
    expect(find.text('Indexing Vacation'), findsNothing);
    expect(find.text('disk offline'), findsOneWidget);
    expect(find.text('No albums yet'), findsOneWidget);
    expect(find.text('Add folders'), findsOneWidget);
  });

  testWidgets('adding another gallery folder keeps the albums and says so',
      (tester) async {
    await tester.runAsync(() async {
      final root = await repository.addRoot(
        source: 'disk',
        path: '/Pictures',
        kind: LibraryKind.gallery,
      );
      final album = await repository.upsertAlbum(
        rootId: root.id,
        source: 'disk',
        path: '/Pictures/Vacation',
        name: 'Vacation',
      );
      await repository.updateAlbumSummary(
        album.id,
        itemCount: 0,
        coverPath: null,
      );
      await library.reload();
      await library.ensureGalleryAlbums();
    });
    library.debugApplyScan(
      busy: true,
      kind: LibraryKind.gallery,
      path: '/Pictures/More',
    );
    await pump(tester, const GalleryScreen());
    await tester.pump();
    expect(find.text('Vacation'), findsOneWidget);
    expect(find.text('Indexing More'), findsOneWidget);
    expect(find.text('No albums yet'), findsNothing);
  });

  testWidgets('music shows indexing, then the empty state, and scan errors',
      (tester) async {
    library.debugApplyScan(
      busy: true,
      kind: LibraryKind.music,
      path: '/Music/Rock',
    );
    await pump(tester, const MusicScreen());
    expect(find.text('Indexing Rock'), findsOneWidget);
    expect(find.text('Add folders'), findsNothing);
    expect(find.text('No music yet'), findsNothing);

    library.debugApplyScan(
      busy: false,
      kind: LibraryKind.music,
      error: 'scan failed',
    );
    await tester.pump();
    expect(find.text('scan failed'), findsOneWidget);
    expect(find.text('No music yet'), findsOneWidget);
  });

  testWidgets('folder play queues tracks under the folders on screen',
      (tester) async {
    await tester.runAsync(() async {
      final root = await repository.addRoot(
        source: 'disk',
        path: '/Music',
        kind: LibraryKind.music,
      );
      Future<void> add(String folder, String title) {
        return repository.upsertTrack(
          TrackWrite(
            rootId: root.id,
            source: 'disk',
            path: '$folder/$title.mp3',
            folderPath: folder,
            name: '$title.mp3',
            size: 4,
            title: title,
            artist: 'A',
            album: 'B',
          ),
        );
      }

      await add('/Music/Album', 'Nested');
      await add('/Music/Other', 'Zeta');
      await library.reload();
      final under = await repository.tracksUnder(
        source: 'disk',
        folderPath: '/Music',
      );
      expect(under.map((track) => track.title).toList(), ['Nested', 'Zeta']);
    });

    final transport = _FakeTransport();
    addTearDown(transport.close);
    final client = FileBrowserClient(baseUrl: 'https://example.com')
      ..adoptToken('tok')
      ..setSource('disk');
    final signedIn = _QuietAuth(prefs, client: client);
    final player = PlaybackController(
      auth: signedIn,
      library: library,
      transport: transport,
    );
    addTearDown(player.dispose);

    Future<void> open(Widget page) {
      return tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<PreferencesStore>.value(value: prefs),
            ChangeNotifierProvider<AuthController>.value(value: signedIn),
            ChangeNotifierProvider<LibraryController>.value(value: library),
            ChangeNotifierProvider<PlaybackController>.value(value: player),
          ],
          child: l10nWrap(page),
        ),
      );
    }

    await open(
      const MusicFolderPage(
        key: ValueKey('empty'),
        source: 'disk',
        path: '/Empty',
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Play in order'))
          .onPressed,
      isNull,
    );

    await open(
      const MusicFolderPage(
        key: ValueKey('music'),
        source: 'disk',
        path: '/Music',
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pump();
    expect(find.text('Album'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Play in order'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Play in order'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(
      transport.loaded.map((clip) => clip.track.title).toList(),
      ['Nested', 'Zeta'],
    );
    final folderOrigin = player.origin;
    expect(folderOrigin, isA<FolderOrigin>());
    await open(screenForOrigin(folderOrigin!));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pump();
    expect(find.text('Nested'), findsOneWidget);
    expect(find.text('Zeta'), findsOneWidget);
    expect(find.text('Album'), findsNothing);
    expect(find.byIcon(Icons.folder), findsNothing);

    transport.loaded = const [];
    await open(const MusicFoldersScreen());
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Play in order'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(
      transport.loaded.map((clip) => clip.track.title).toList(),
      ['Nested', 'Zeta'],
    );
    final rootsOrigin = player.origin;
    expect(rootsOrigin, isA<FoldersOrigin>());
    expect((rootsOrigin! as FoldersOrigin).roots, isNotEmpty);
    await open(screenForOrigin(rootsOrigin));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pump();
    expect(find.text('Nested'), findsOneWidget);
    expect(find.text('Zeta'), findsOneWidget);
    expect(find.byIcon(Icons.folder), findsNothing);
  });
}

int _place(WidgetTester tester, String text) {
  final offset = tester.getTopLeft(find.text(text));
  return (offset.dy * 100000 + offset.dx).round();
}

List<String> _cacheKeysInOrder(WidgetTester tester) {
  final images = tester
      .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
      .toList();
  images.sort((a, b) {
    final left = tester.getTopLeft(find.byWidget(a));
    final right = tester.getTopLeft(find.byWidget(b));
    return (left.dy * 100000 + left.dx).compareTo(right.dy * 100000 + right.dx);
  });
  return [for (final image in images) image.cacheKey ?? ''];
}

MusicTrack _track({
  required int id,
  required String title,
  String path = '/Music/yellow.mp3',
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
    artist: 'Coldplay',
    album: 'Parachutes',
    favorite: false,
    playCount: 0,
    metadataPending: false,
    durationSeconds: 100,
    codec: 'mp3',
    sampleRate: 44100,
    bitrate: 320000,
  );
}

class _QuietAuth extends AuthController {
  _QuietAuth(PreferencesStore prefs, {this.client}) : super(prefs: prefs);

  @override
  final FileBrowserClient? client;

  @override
  FbUser? get user => FbUser(username: 'ada', canCreate: true, canModify: true);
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

  List<PlaybackClip> loaded = const [];

  @override
  Future<void> load({
    required List<PlaybackClip> clips,
    required int index,
    Duration initialPosition = Duration.zero,
  }) async {
    loaded = clips;
  }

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
