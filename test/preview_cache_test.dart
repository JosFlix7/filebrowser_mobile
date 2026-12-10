import 'package:filebrowser_mobile/src/ui/preview_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const source = 'disk';
  const path = '/Pictures/a.jpg';
  const modified = '2024-01-01T00:00:00Z';

  String key({int size = 10, String? stamp = modified, String? preview}) {
    return previewCacheKey(
      source: source,
      path: path,
      size: size,
      modified: stamp,
      previewSize: preview ?? previewSizeSmall,
    );
  }

  test('preview cache key changes when size or modified changes', () {
    final original = key();
    expect(key(size: 11), isNot(original));
    expect(key(stamp: '2024-06-01T00:00:00Z'), isNot(original));
    expect(key(preview: previewSizeLarge), isNot(original));
    expect(key(), original);
  });

  test('stored previews stay fresh far longer than Cache-Control private', () {
    final received = DateTime.utc(2026, 6, 1);
    expect(
        previewValidTill(received).difference(received), previewCacheLifetime);
    expect(previewCacheLifetime.inDays, greaterThanOrEqualTo(365 * 100));
    expect(previewCacheObjectCap, 1 << 30);
  });

  test('network cover keys follow the track and skip local files', () {
    final url = networkCoverCacheKey(
      art: 'https://cdn.example/a.jpg',
      source: source,
      path: '/Music/a.mp3',
      size: 20,
      modified: modified,
    );
    final changed = networkCoverCacheKey(
      art: 'https://cdn.example/a.jpg',
      source: source,
      path: '/Music/a.mp3',
      size: 21,
      modified: modified,
    );
    expect(url, isNotNull);
    expect(changed, isNot(url));
    expect(
      networkCoverCacheKey(
        art: '/tmp/cover.img',
        source: source,
        path: '/Music/a.mp3',
        size: 20,
        modified: modified,
      ),
      isNull,
    );
    expect(
      networkCoverCacheKey(
        art: null,
        source: source,
        path: '/Music/a.mp3',
        size: 20,
        modified: modified,
      ),
      isNull,
    );
  });
}
