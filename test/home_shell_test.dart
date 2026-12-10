import 'package:dio/dio.dart';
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
import 'package:filebrowser_mobile/src/ui/home_shell.dart';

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

ResponseBody _tree(RequestOptions o) {
  final path = o.uri.queryParameters['path'] ?? '/';
  switch (path) {
    case '/docs':
      return MockAdapter.json({
        'path': '/docs',
        'name': 'docs',
        'size': 0,
        'isDir': true,
        'items': [
          {
            'path': '/docs/note.txt',
            'name': 'note.txt',
            'size': 5,
            'isDir': false
          },
        ],
      });
    default:
      return MockAdapter.json({
        'path': '/',
        'name': '/',
        'size': 0,
        'isDir': true,
        'items': [
          {'path': '/docs', 'name': 'docs', 'size': 0, 'isDir': true},
          {'path': '/root.txt', 'name': 'root.txt', 'size': 10, 'isDir': false},
        ],
      });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ReceiveSharingIntent.setMockValues(
      initialMedia: const [],
      mediaStream: const Stream.empty(),
    );
  });

  Future<void> pumpShell(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.create();
    final client = FileBrowserClient(
      baseUrl: 'https://demo.example.com',
      adapter: MockAdapter(_tree),
    )..adoptToken('tok');
    final auth = _FakeAuth(
      client,
      FbUser(username: 'u', canCreate: true, canModify: true),
      prefs,
    );
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<PreferencesStore>.value(value: prefs),
        Provider<TransferService>(create: (_) => TransferService()),
        ChangeNotifierProvider<AuthController>.value(value: auth),
      ],
      child: l10nWrap(const HomeShell()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('files is selected and other tabs keep the open folder',
      (tester) async {
    await pumpShell(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('root.txt'), findsOneWidget);
    expect(find.text('No albums yet'), findsNothing);

    final slot = tester.getRect(find.byType(MiniPlayerSlot));
    final nav = tester.getRect(find.byType(NavigationBar));
    expect(slot.height, 0);
    expect(slot.bottom, lessThanOrEqualTo(nav.top));

    await tester.tap(find.text('docs'));
    await tester.pumpAndSettle();
    expect(find.text('note.txt'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.photo_library_outlined));
    await tester.pumpAndSettle();
    expect(find.text('No albums yet'), findsOneWidget);
    expect(find.text('note.txt'), findsNothing);

    await tester.tap(find.byIcon(Icons.library_music_outlined));
    await tester.pumpAndSettle();
    expect(find.text('No music yet'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.folder_outlined));
    await tester.pumpAndSettle();
    expect(find.text('note.txt'), findsOneWidget);
    expect(find.text('No music yet'), findsNothing);
  });

  testWidgets('system back walks up inside the files tab and the shell stays',
      (tester) async {
    await pumpShell(tester);

    await tester.tap(find.text('docs'));
    await tester.pumpAndSettle();
    expect(find.text('note.txt'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('root.txt'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isFalse);
    expect(find.text('root.txt'), findsOneWidget);
  });

  testWidgets('selection bar sits above the shell navigation bar',
      (tester) async {
    await pumpShell(tester);

    await tester.longPress(find.text('root.txt'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    final selection = tester.getRect(find.byType(BottomAppBar));
    final nav = tester.getRect(find.byType(NavigationBar));
    expect(selection.bottom, lessThanOrEqualTo(nav.top));
  });
}
