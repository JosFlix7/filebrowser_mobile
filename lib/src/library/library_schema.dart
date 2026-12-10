import 'package:sqflite/sqflite.dart';

/// Schema version of the on-device gallery and music index.
const int librarySchemaVersion = 1;

/// Creates the library tables. Foreign keys cascade so removing a root drops
/// its albums, tracks, and the playlist rows that pointed at those tracks.
/// Playlist rows themselves stay.
Future<void> createLibrarySchema(DatabaseExecutor db) async {
  const statements = <String>[
    '''
CREATE TABLE roots (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL,
  path TEXT NOT NULL,
  kind TEXT NOT NULL,
  UNIQUE (source, path, kind)
)''',
    '''
CREATE TABLE albums (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  root_id INTEGER NOT NULL REFERENCES roots(id) ON DELETE CASCADE,
  source TEXT NOT NULL,
  path TEXT NOT NULL,
  name TEXT NOT NULL,
  item_count INTEGER NOT NULL DEFAULT 0,
  cover_path TEXT,
  UNIQUE (source, path)
)''',
    '''
CREATE TABLE album_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  album_id INTEGER NOT NULL REFERENCES albums(id) ON DELETE CASCADE,
  source TEXT NOT NULL,
  path TEXT NOT NULL,
  name TEXT NOT NULL,
  size INTEGER NOT NULL,
  modified TEXT,
  media_kind TEXT NOT NULL,
  UNIQUE (album_id, path)
)''',
    '''
CREATE TABLE tracks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  root_id INTEGER NOT NULL REFERENCES roots(id) ON DELETE CASCADE,
  source TEXT NOT NULL,
  path TEXT NOT NULL,
  folder_path TEXT NOT NULL,
  name TEXT NOT NULL,
  size INTEGER NOT NULL,
  modified TEXT,
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  album TEXT NOT NULL,
  track_number INTEGER,
  duration_seconds INTEGER,
  codec TEXT,
  sample_rate INTEGER,
  bitrate INTEGER,
  album_art TEXT,
  favorite INTEGER NOT NULL DEFAULT 0,
  play_count INTEGER NOT NULL DEFAULT 0,
  metadata_pending INTEGER NOT NULL DEFAULT 0,
  UNIQUE (source, path)
)''',
    '''
CREATE TABLE playlists (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  created_ms INTEGER NOT NULL
)''',
    '''
CREATE TABLE playlist_entries (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
  track_id INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
  position INTEGER NOT NULL
)''',
    'CREATE INDEX idx_albums_root ON albums(root_id)',
    'CREATE INDEX idx_album_items_album ON album_items(album_id)',
    'CREATE INDEX idx_tracks_root ON tracks(root_id)',
    'CREATE INDEX idx_tracks_folder ON tracks(source, folder_path)',
    'CREATE INDEX idx_tracks_artist_album ON tracks(artist, album)',
    '''
CREATE INDEX idx_playlist_entries_order
  ON playlist_entries(playlist_id, position)''',
    'CREATE INDEX idx_playlist_entries_track ON playlist_entries(track_id)',
  ];
  for (final statement in statements) {
    await db.execute(statement);
  }
}
