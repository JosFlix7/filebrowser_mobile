import 'package:filebrowser_mobile/src/api/models.dart';
import 'package:filebrowser_mobile/src/library/media_scanner.dart';
import 'package:flutter_test/flutter_test.dart';

FbResource _file(String name, String? modified) {
  return FbResource(
    path: '/Album/$name',
    name: name,
    size: 1,
    isDir: false,
    modified: modified,
  );
}

void main() {
  test('cover is the newest direct image, not the newest video', () {
    final cover = albumCoverPath([
      _file('aaa.jpg', '2020-01-01T00:00:00Z'),
      _file('zzz.jpg', '2024-01-01T00:00:00Z'),
      _file('clip.mp4', '2026-01-01T00:00:00Z'),
    ]);
    expect(cover, '/Album/zzz.jpg');
  });

  test('a missing image date loses to a dated image', () {
    expect(
      albumCoverPath([
        _file('aaa.jpg', null),
        _file('zzz.jpg', '2024-01-01T00:00:00Z'),
      ]),
      '/Album/zzz.jpg',
    );
  });

  test('an undated image still beats a newer video', () {
    expect(
      albumCoverPath([
        _file('aaa.jpg', null),
        _file('clip.mp4', '2026-01-01T00:00:00Z'),
      ]),
      '/Album/aaa.jpg',
    );
  });

  test('without an image the newest video is the cover', () {
    expect(
      albumCoverPath([
        _file('aaa.mp4', '2020-01-01T00:00:00Z'),
        _file('zzz.mp4', '2024-01-01T00:00:00Z'),
        _file('mmm.mp4', null),
      ]),
      '/Album/zzz.mp4',
    );
  });

  test('undated files tie-break by name', () {
    expect(
      albumCoverPath([
        _file('zzz.jpg', null),
        _file('aaa.jpg', 'not-a-date'),
      ]),
      '/Album/aaa.jpg',
    );
  });
}
