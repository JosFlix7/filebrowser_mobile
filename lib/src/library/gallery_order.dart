import '../api/models.dart';
import 'library_models.dart';

/// Parsed server timestamp, or null when it is missing or not a date.
DateTime? galleryModifiedAt(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

/// Orders two modified timestamps. Missing dates sort last in both directions.
int compareGalleryModified(
  String? a,
  String? b, {
  required bool newestFirst,
}) {
  final left = galleryModifiedAt(a);
  final right = galleryModifiedAt(b);
  if (left == null && right == null) return 0;
  if (left == null) return 1;
  if (right == null) return -1;
  final cmp = left.compareTo(right);
  return newestFirst ? -cmp : cmp;
}

/// Latest parseable timestamp in [values], or null when none have a date.
String? newestGalleryModified(Iterable<String?> values) {
  DateTime? bestAt;
  String? best;
  for (final value in values) {
    final parsed = galleryModifiedAt(value);
    if (parsed == null) continue;
    if (bestAt == null || parsed.isAfter(bestAt)) {
      bestAt = parsed;
      best = value;
    }
  }
  return best;
}

/// Albums ordered by the newest direct item. Undated albums sort last.
List<GalleryAlbum> sortGalleryAlbums(
  List<GalleryAlbum> albums, {
  required bool newestFirst,
}) {
  final copy = [...albums];
  copy.sort((a, b) {
    final byDate = compareGalleryModified(
      a.newestModified,
      b.newestModified,
      newestFirst: newestFirst,
    );
    if (byDate != 0) return byDate;
    return naturalCompare(a.name, b.name);
  });
  return copy;
}

/// Photos and videos ordered by their own modified time. Undated items last.
List<GalleryItem> sortGalleryItems(
  List<GalleryItem> items, {
  required bool newestFirst,
}) {
  final copy = [...items];
  copy.sort((a, b) {
    final byDate = compareGalleryModified(
      a.modified,
      b.modified,
      newestFirst: newestFirst,
    );
    if (byDate != 0) return byDate;
    return naturalCompare(a.name, b.name);
  });
  return copy;
}
