/// The list that was on screen when the queue was built.
///
/// "Back to list" opens this again. The queue itself is only that list.
sealed class QueueOrigin {
  const QueueOrigin();
}

class AllSongsOrigin extends QueueOrigin {
  const AllSongsOrigin();
}

class FolderOrigin extends QueueOrigin {
  const FolderOrigin({required this.source, required this.path});

  final String source;
  final String path;
}

/// One indexed music root that contributed tracks to a folder-structure queue.
class FolderRoot {
  const FolderRoot({required this.source, required this.path});

  final String source;
  final String path;
}

/// The folder-structure root list, when the queue is every track under the
/// folders that list was showing. [roots] is those folders; an empty list
/// means the music roots stored on the device, not the whole library.
class FoldersOrigin extends QueueOrigin {
  const FoldersOrigin([this.roots = const []]);

  final List<FolderRoot> roots;
}

class AlbumsOrigin extends QueueOrigin {
  const AlbumsOrigin();
}

class ArtistsOrigin extends QueueOrigin {
  const ArtistsOrigin();
}

class AlbumOrigin extends QueueOrigin {
  const AlbumOrigin({required this.album, required this.artist});

  final String album;
  final String artist;
}

class ArtistOrigin extends QueueOrigin {
  const ArtistOrigin(this.artist);

  final String artist;
}

class PlaylistOrigin extends QueueOrigin {
  const PlaylistOrigin({required this.id, required this.name});

  final int id;
  final String name;
}

/// The playlist list itself, when the queue is every visible playlist.
class PlaylistsOrigin extends QueueOrigin {
  const PlaylistsOrigin();
}

class MostPlayedOrigin extends QueueOrigin {
  const MostPlayedOrigin();
}

class FavoritesOrigin extends QueueOrigin {
  const FavoritesOrigin();
}

class SearchOrigin extends QueueOrigin {
  const SearchOrigin(this.query);

  final String query;
}
