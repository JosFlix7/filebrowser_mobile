import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:filebrowser_mobile/src/api/filebrowser_client.dart';
import 'package:filebrowser_mobile/src/api/models.dart';
import 'package:filebrowser_mobile/src/auth/auth_controller.dart';
import 'package:filebrowser_mobile/src/data/preferences_store.dart';
import 'package:filebrowser_mobile/src/transfers/transfer_service.dart';
import 'package:filebrowser_mobile/src/ui/browser_screen.dart';

import 'support/l10n.dart';
import 'support/mock_adapter.dart';

class _FakeAuth extends AuthController {
  _FakeAuth(this._client, this._user, PreferencesStore prefs)
      : super(prefs: prefs);
  final FileBrowserClient _client;
  final FbUser _user;
  @override
  FileBrowserClient? get client => _client;
  @override
  FbUser? get user => _user;
}

Widget _harness(PreferencesStore prefs) {
  final client = FileBrowserClient(
    baseUrl: 'https://demo.example.com',
    adapter: MockAdapter(
      (_) => MockAdapter.json({
        'path': '/',
        'name': '/',
        'size': 0,
        'isDir': true,
        'items': [
          {'path': '/a.txt', 'name': 'a.txt', 'size': 10, 'isDir': false},
          {'path': '/b.txt', 'name': 'b.txt', 'size': 30, 'isDir': false},
        ],
      }),
    ),
  )..adoptToken('tok');
  final auth = _FakeAuth(
    client,
    FbUser(username: 'u', canCreate: true, canModify: true),
    prefs,
  );
  return MultiProvider(
    providers: [
      Provider<PreferencesStore>.value(value: prefs),
      Provider<TransferService>(create: (_) => TransferService()),
      ChangeNotifierProvider<AuthController>.value(value: auth),
    ],
    child: l10nWrap(const BrowserScreen()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ReceiveSharingIntent.setMockValues(
      initialMedia: const [],
      mediaStream: const Stream.empty(),
    );
  });

  testWidgets('defaults to the grid and persists a switch to the list',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.create();

    await tester.pumpWidget(_harness(prefs));
    await tester.pumpAndSettle();

    expect(prefs.viewMode, BrowserViewMode.grid);
    expect(find.text('10 B · Unknown'), findsNothing);
    expect(find.byTooltip('List view'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();

    expect(prefs.viewMode, BrowserViewMode.list);
    expect(find.text('10 B · Unknown'), findsOneWidget);
    expect(find.text('30 B · Unknown'), findsOneWidget);
    expect(find.byTooltip('Grid view'), findsOneWidget);

    final reopened = await PreferencesStore.create();
    expect(reopened.viewMode, BrowserViewMode.list);
  });

  testWidgets('a stored list mode shows size and date and still selects',
      (tester) async {
    SharedPreferences.setMockInitialValues({'pref_view_mode': 'list'});
    final prefs = await PreferencesStore.create();

    await tester.pumpWidget(_harness(prefs));
    await tester.pumpAndSettle();

    expect(find.text('10 B · Unknown'), findsOneWidget);
    expect(find.byIcon(Icons.grid_view), findsOneWidget);

    await tester.longPress(find.text('a.txt'));
    await tester.pumpAndSettle();

    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsNothing);
  });

  testWidgets('list rows use the preview thumbnail for images and videos',
      (tester) async {
    SharedPreferences.setMockInitialValues({'pref_view_mode': 'list'});
    final prefs = await PreferencesStore.create();
    final client = FileBrowserClient(
      baseUrl: 'https://demo.example.com',
      adapter: MockAdapter(
        (_) => MockAdapter.json({
          'path': '/',
          'name': '/',
          'size': 0,
          'isDir': true,
          'items': [
            {
              'path': '/photo.jpg',
              'name': 'photo.jpg',
              'size': 20,
              'isDir': false,
              'modified': '2024-01-01T00:00:00Z',
            },
            {
              'path': '/clip.mp4',
              'name': 'clip.mp4',
              'size': 40,
              'isDir': false,
            },
            {'path': '/note.txt', 'name': 'note.txt', 'size': 5, 'isDir': false},
          ],
        }),
      ),
    )..adoptToken('tok');
    final auth = _FakeAuth(
      client,
      FbUser(username: 'u', canCreate: true, canModify: true),
      prefs,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesStore>.value(value: prefs),
          Provider<TransferService>(create: (_) => TransferService()),
          ChangeNotifierProvider<AuthController>.value(value: auth),
        ],
        child: l10nWrap(const BrowserScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('20 B ·'), findsOneWidget);
    expect(find.textContaining('5 B ·'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'photo.jpg'),
        matching: find.byType(CachedNetworkImage),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'clip.mp4'),
        matching: find.byType(CachedNetworkImage),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'note.txt'),
        matching: find.byType(CachedNetworkImage),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'note.txt'),
        matching: find.byIcon(Icons.description),
      ),
      findsOneWidget,
    );
  });
}
