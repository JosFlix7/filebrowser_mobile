import 'package:filebrowser_mobile/src/library/gallery_order.dart';
import 'package:filebrowser_mobile/src/library/library_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('missing dates sort last in both directions', () {
    final dated = ['2024-03-01T00:00:00Z', null, '2024-01-01T00:00:00Z', ''];
    final newest = [...dated]..sort(
        (a, b) => compareGalleryModified(a, b, newestFirst: true),
      );
    final oldest = [...dated]..sort(
        (a, b) => compareGalleryModified(a, b, newestFirst: false),
      );
    expect(newest, [
      '2024-03-01T00:00:00Z',
      '2024-01-01T00:00:00Z',
      null,
      '',
    ]);
    expect(oldest, [
      '2024-01-01T00:00:00Z',
      '2024-03-01T00:00:00Z',
      null,
      '',
    ]);
  });

  test('albums use the newest direct item and undated albums stay last', () {
    GalleryAlbum album(String name, String? newest) {
      return GalleryAlbum(
        id: name.hashCode,
        rootId: 1,
        source: 'disk',
        path: '/Pictures/$name',
        name: name,
        itemCount: 1,
        newestModified: newest,
      );
    }

    final albums = [
      album('Older', '2020-01-01T00:00:00Z'),
      album('Undated', null),
      album('Newer', '2024-01-01T00:00:00Z'),
    ];
    expect(
      sortGalleryAlbums(albums, newestFirst: true).map((a) => a.name),
      ['Newer', 'Older', 'Undated'],
    );
    expect(
      sortGalleryAlbums(albums, newestFirst: false).map((a) => a.name),
      ['Older', 'Newer', 'Undated'],
    );
  });
}
