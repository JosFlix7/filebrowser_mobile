import 'dart:typed_data';

// Parsed `GET /api/media/metadata` bodies (Quantum v2.0.2).
//
// A directory response uses the same shape as a resources listing. Audio files
// sit in `files` (the web client also reads `items`) and each one carries a
// `metadata` object. Field names follow the Go API's camelCase; snake_case
// aliases are accepted so a slightly different build still indexes.

/// Tags for one audio file. Missing or unreadable fields are null.
class FbMediaMetadata {
  const FbMediaMetadata({
    this.title,
    this.artist,
    this.album,
    this.track,
    this.durationSeconds,
    this.bitrate,
    this.sampleRate,
    this.codec,
    this.albumArt,
  });

  final String? title;
  final String? artist;
  final String? album;

  /// Track number. Zero and negative values are treated as absent.
  final int? track;

  /// Duration in seconds, matching Quantum's integer `duration`.
  final int? durationSeconds;

  /// Raw bitrate from the API (typically bits per second).
  final int? bitrate;

  /// Raw sample rate from the API (typically Hz).
  final int? sampleRate;
  final String? codec;

  /// Album art as returned: a base64 string, an `http(s)` URL, a byte list,
  /// or null when the field is missing or not a shape we can store.
  final Object? albumArt;

  factory FbMediaMetadata.fromJson(Map<String, dynamic> json) {
    return FbMediaMetadata(
      title: _optionalString(_field(json, const ['title', 'Title'])),
      artist: _optionalString(_field(json, const ['artist', 'Artist'])),
      album: _optionalString(_field(json, const ['album', 'Album'])),
      track: _positiveInt(
        _field(json, const ['track', 'trackNumber', 'track_number', 'Track']),
      ),
      durationSeconds: _durationSeconds(json),
      bitrate: _positiveInt(
        _field(json, const ['bitrate', 'bitRate', 'bit_rate']),
      ),
      sampleRate: _positiveInt(
        _field(json, const ['sampleRate', 'sample_rate']),
      ),
      codec: _optionalString(_field(json, const ['codec', 'Codec'])),
      albumArt: _albumArt(
        _field(json, const ['albumArt', 'album_art', 'albumArtUrl', 'picture']),
      ),
    );
  }
}

/// One file inside a media-metadata listing.
class FbMediaEntry {
  const FbMediaEntry({required this.name, this.path, this.metadata});

  final String name;
  final String? path;
  final FbMediaMetadata? metadata;

  factory FbMediaEntry.fromJson(Map<String, dynamic> json) {
    final Object? meta = json['metadata'] as Object?;
    return FbMediaEntry(
      name: _optionalString(json['name'] as Object?) ?? '',
      path: _optionalString(json['path'] as Object?),
      metadata: meta is Map
          ? FbMediaMetadata.fromJson(Map<String, dynamic>.from(meta))
          : null,
    );
  }
}

/// Files from one `GET /api/media/metadata` response.
class FbMediaListing {
  const FbMediaListing({this.items = const []});

  /// Audio (and any other) entries. Folders are not included.
  final List<FbMediaEntry> items;

  factory FbMediaListing.fromJson(Map<String, dynamic> json) {
    final items = <FbMediaEntry>[];
    final seen = <String>{};

    void addList(Object? raw) {
      if (raw is! List) return;
      for (final element in raw) {
        final Object? item = element as Object?;
        if (item is! Map) continue;
        final entry = FbMediaEntry.fromJson(Map<String, dynamic>.from(item));
        final key = entry.path ?? entry.name;
        if (key.isEmpty || !seen.add(key)) continue;
        items.add(entry);
      }
    }

    // Go encodes the directory's files under `files`. Some clients surface
    // the same list as `items`. Files win when a name appears in both.
    addList(json['files'] as Object?);
    addList(json['items'] as Object?);

    if (items.isEmpty) {
      final Object? meta = json['metadata'] as Object?;
      final type = _optionalString(json['type'] as Object?);
      if (meta is Map && type != 'directory') {
        items.add(FbMediaEntry.fromJson(json));
      }
    }
    return FbMediaListing(items: items);
  }
}

Object? _field(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    if (!json.containsKey(key)) continue;
    final Object? value = json[key] as Object?;
    if (value != null) return value;
  }
  return null;
}

String? _optionalString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _intOf(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.round();
  }
  return null;
}

int? _positiveInt(Object? value) {
  final parsed = _intOf(value);
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}

int? _durationSeconds(Map<String, dynamic> json) {
  final seconds = _intOf(
    _field(json, const ['duration', 'durationSeconds', 'duration_seconds']),
  );
  if (seconds != null) return seconds < 0 ? null : seconds;
  final millis = _intOf(_field(json, const ['durationMs', 'duration_ms']));
  if (millis == null || millis < 0) return null;
  return (millis / 1000).round();
}

/// Keeps a string or a byte list. Anything else (objects, numbers) is dropped
/// so a surprising art payload cannot fail the scan.
Object? _albumArt(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  if (value is List || value is Uint8List) return value;
  return null;
}
