import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_controller.dart';
import '../playback/playback_controller.dart';
import 'browser_screen.dart';
import 'gallery/gallery_screen.dart';
import 'music/music_routes.dart';
import 'music/music_screen.dart';
import 'playback/mini_player.dart';
import 'library_controller.dart';

/// Signed-in container: Files, Gallery, and Music, each with its own
/// [Navigator]. The queue bar sits above the section bar only on Music.
///
/// Files is selected on entry. Tab bodies stay mounted, so a folder, album,
/// or list that was open is still there when the user comes back.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _pages = <Widget>[
    BrowserScreen(),
    GalleryScreen(),
    MusicScreen(),
  ];

  int _index = 0;
  var _controllersReady = false;
  LibraryController? _library;
  PlaybackController? _playback;
  final ValueNotifier<bool> _nowPlaying = ValueNotifier(false);

  final _navigatorKeys = List<GlobalKey<NavigatorState>>.generate(
    _pages.length,
    (_) => GlobalKey<NavigatorState>(),
  );

  late final _NowPlayingObserver _observer = _NowPlayingObserver(_nowPlaying);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controllersReady) return;
    final auth = context.read<AuthController>();
    final library = LibraryController(auth: auth);
    _library = library;
    _playback = PlaybackController(auth: auth, library: library);
    _controllersReady = true;
  }

  @override
  void dispose() {
    _playback?.dispose();
    _library?.dispose();
    _nowPlaying.dispose();
    super.dispose();
  }

  void _openNowPlaying() {
    setState(() => _index = 2);
    final nav = _navigatorKeys[2].currentState;
    if (nav == null) return;
    var found = false;
    nav.popUntil((route) {
      if (route.settings.name == nowPlayingRouteName) {
        found = true;
        return true;
      }
      return route.isFirst;
    });
    if (!found) nav.push(buildNowPlayingRoute());
  }

  void _backToList() {
    final origin = _playback?.origin;
    setState(() => _index = 2);
    final nav = _navigatorKeys[2].currentState;
    if (nav == null) return;
    nav.popUntil((route) => route.isFirst);
    if (origin == null) return;
    nav.push(routeForOrigin(origin));
  }

  void _musicHome() {
    setState(() => _index = 2);
    _navigatorKeys[2].currentState?.popUntil((route) => route.isFirst);
  }

  void _globalSearch() {
    setState(() => _index = 2);
    _navigatorKeys[2].currentState?.push(buildGlobalSearchRoute());
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    final playback = _playback;
    if (library == null || playback == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final loc = AppLocalizations.of(context);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<LibraryController>.value(value: library),
        ChangeNotifierProvider<PlaybackController>.value(value: playback),
      ],
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < _pages.length; i++)
              _ShellTab(
                navigatorKey: _navigatorKeys[i],
                active: i == _index,
                observers: i == 2 ? [_observer] : const [],
                child: _pages[i],
              ),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _nowPlaying,
              builder: (context, nowPlaying, _) {
                return MiniPlayerSlot(
                  visible: _index == 2,
                  showRouteActions: nowPlaying,
                  onOpenNowPlaying: _openNowPlaying,
                  onBackToList: _backToList,
                  onMusicHome: _musicHome,
                  onSearch: _globalSearch,
                );
              },
            ),
            NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (value) => setState(() => _index = value),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.folder_outlined),
                  selectedIcon: const Icon(Icons.folder),
                  label: loc.navFiles,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.photo_library_outlined),
                  selectedIcon: const Icon(Icons.photo_library),
                  label: loc.navGallery,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.library_music_outlined),
                  selectedIcon: const Icon(Icons.library_music),
                  label: loc.navMusic,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Queue bar above the section [NavigationBar], only while Music is selected.
///
/// With no queue, or on Files and Gallery, the slot is zero height. While now
/// playing is the visible music route, the slot is the three list actions
/// instead of the track summary.
class MiniPlayerSlot extends StatelessWidget {
  const MiniPlayerSlot({
    super.key,
    this.visible = true,
    required this.showRouteActions,
    required this.onOpenNowPlaying,
    required this.onBackToList,
    required this.onMusicHome,
    required this.onSearch,
  });

  /// False on Files and Gallery, so a playing queue stays off those tabs.
  final bool visible;
  final bool showRouteActions;
  final VoidCallback onOpenNowPlaying;
  final VoidCallback onBackToList;
  final VoidCallback onMusicHome;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return QueueSlot(
      showRouteActions: showRouteActions,
      onOpenNowPlaying: onOpenNowPlaying,
      onBackToList: onBackToList,
      onMusicHome: onMusicHome,
      onSearch: onSearch,
    );
  }
}

class _NowPlayingObserver extends NavigatorObserver {
  _NowPlayingObserver(this.flag);

  final ValueNotifier<bool> flag;

  void _sync(Route<dynamic>? route) {
    final visible = route?.settings.name == nowPlayingRouteName;
    if (flag.value != visible) flag.value = visible;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _sync(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _sync(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _sync(newRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _sync(previousRoute);
  }
}

class _ShellTab extends StatelessWidget {
  const _ShellTab({
    required this.navigatorKey,
    required this.active,
    required this.child,
    this.observers = const [],
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final bool active;
  final Widget child;
  final List<NavigatorObserver> observers;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: NavigatorPopHandler<void>(
          enabled: active,
          // Every tab registers a pop handler on the shell route, and a
          // blocked pop notifies all of them. Only the visible tab may pop.
          onPopWithResult:
              active ? (void _) => navigatorKey.currentState?.maybePop() : null,
          child: Focus(
            canRequestFocus: active,
            skipTraversal: !active,
            descendantsAreFocusable: active,
            child: Navigator(
              key: navigatorKey,
              observers: observers,
              onGenerateRoute: (settings) {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (context) => child,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
