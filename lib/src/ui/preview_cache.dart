import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// How long a preview stays fresh. Age cleanup and the stored `validTill`
/// both use this, so a library is not deleted because the clock moved.
const Duration previewCacheLifetime = Duration(days: 365 * 100);

/// Capacity passed to cache cleanup. That query uses SQL `OFFSET` equal to
/// this value, so a real library never reaches the rows that would be
/// evicted.
const int previewCacheObjectCap = 1 << 30;

/// Grid and search thumbnails, and gallery album tiles.
const String previewSizeSmall = 'small';

/// The large photo page.
const String previewSizeLarge = 'large';

/// An http(s) music cover, which is not a small/large server preview.
const String previewSizeCover = 'cover';

/// Identity of one cached server image.
///
/// [size] and [modified] are the server file's, so a changed file downloads
/// a new preview. [previewSize] keeps the small thumbnail and the large page
/// from sharing bytes. Fields are length-prefixed so a path cannot collide
/// with the numbers around it.
String previewCacheKey({
  required String source,
  required String path,
  required int size,
  required String? modified,
  required String previewSize,
}) {
  return '${_field(source)}${_field(path)}${_field('$size')}'
      '${_field(modified ?? '')}${_field(previewSize)}';
}

/// Key for an http(s) cover, or null when [art] is missing or a local file.
String? networkCoverCacheKey({
  required String? art,
  required String source,
  required String path,
  required int size,
  required String? modified,
}) {
  if (art == null) return null;
  if (!art.startsWith('http://') && !art.startsWith('https://')) return null;
  return previewCacheKey(
    source: source,
    path: path,
    size: size,
    modified: modified,
    previewSize: previewSizeCover,
  );
}

/// Moment until which a just-downloaded preview is treated as fresh.
///
/// Quantum sends `Cache-Control: private` with no max-age, and the stock
/// file service then keeps the file for only seven days (or drops it
/// immediately on `no-cache`). The cache key is the freshness check, so
/// those headers are not applied.
DateTime previewValidTill(DateTime receivedAt) =>
    receivedAt.add(previewCacheLifetime);

CacheManager? _previewCache;

/// Shared store for gallery tiles, album covers, the large photo page, the
/// file grid, search hits, and http(s) music covers.
///
/// Image bytes go to the temporary directory, which Android deletes with
/// "Clear cache". The library index is a different database and stays in
/// app documents.
CacheManager get previewCache {
  return _previewCache ??= CacheManager(
    Config(
      'serverPreviews',
      stalePeriod: previewCacheLifetime,
      maxNrOfCacheObjects: previewCacheObjectCap,
      fileService: _PreviewFileService(),
    ),
  );
}

String _field(String value) => '${value.length}:$value';

class _PreviewFileService extends HttpFileService {
  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await super.get(url, headers: headers);
    return _LongLivedPreviewResponse(response, DateTime.now());
  }
}

class _LongLivedPreviewResponse implements FileServiceResponse {
  _LongLivedPreviewResponse(this._inner, DateTime receivedAt)
      : validTill = previewValidTill(receivedAt);

  final FileServiceResponse _inner;

  @override
  Stream<List<int>> get content => _inner.content;

  @override
  int? get contentLength => _inner.contentLength;

  @override
  int get statusCode => _inner.statusCode;

  @override
  final DateTime validTill;

  @override
  String? get eTag => _inner.eTag;

  @override
  String get fileExtension => _inner.fileExtension;
}
