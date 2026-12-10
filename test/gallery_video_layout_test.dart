import 'package:filebrowser_mobile/src/api/filebrowser_client.dart';
import 'package:filebrowser_mobile/src/api/models.dart';
import 'package:filebrowser_mobile/src/auth/auth_controller.dart';
import 'package:filebrowser_mobile/src/data/preferences_store.dart';
import 'package:filebrowser_mobile/src/library/library_models.dart';
import 'package:filebrowser_mobile/src/transfers/transfer_service.dart';
import 'package:filebrowser_mobile/src/ui/gallery/gallery_pager.dart';
import 'package:filebrowser_mobile/src/ui/video_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/l10n.dart';
import 'support/mock_adapter.dart';

class _QuietAuth extends AuthController {
  _QuietAuth(this.client, PreferencesStore prefs) : super(prefs: prefs);

  @override
  final FileBrowserClient client;

  @override
  FbUser? get user => FbUser(username: 'ada', canCreate: true, canModify: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a gallery video fills the pager instead of a nested player',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await PreferencesStore.create();
    final client = FileBrowserClient(
      baseUrl: 'https://example.com',
      adapter: MockAdapter((_) => MockAdapter.json({})),
    )
      ..adoptToken('tok')
      ..setSource('disk');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesStore>.value(value: prefs),
          Provider<TransferService>(create: (_) => TransferService()),
          ChangeNotifierProvider<AuthController>.value(
            value: _QuietAuth(client, prefs),
          ),
        ],
        child: l10nWrap(
          GalleryPager(
            client: client,
            initialIndex: 0,
            items: const [
              GalleryItem(
                id: 1,
                albumId: 1,
                source: 'disk',
                path: '/Pictures/clip.mp4',
                name: 'clip.mp4',
                size: 20,
                kind: GalleryMediaKind.video,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final page = tester.getSize(find.byType(PhotoViewGallery));
    final surface = tester.getSize(find.byKey(embeddedVideoSurfaceKey));
    expect(surface.width, page.width);
    expect(surface.height, page.height);
    expect(surface.width, greaterThan(0));
  });
}
