import '../api/models.dart';
import '../library/library_models.dart';

FbResource resourceFromGalleryItem(GalleryItem item) {
  return FbResource(
    path: item.path,
    name: item.name,
    size: item.size,
    isDir: false,
    modified: item.modified,
    type: item.kind == GalleryMediaKind.image ? 'image' : 'video',
  );
}

FbResource resourceFromTrack(MusicTrack track) {
  return FbResource(
    path: track.path,
    name: track.name,
    size: track.size,
    isDir: false,
    modified: track.modified,
    type: 'audio',
  );
}
