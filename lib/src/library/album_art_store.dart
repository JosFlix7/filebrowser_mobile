import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Upper bound matching Quantum's album-art cap, so one cover cannot fill
/// the phone.
const int _maxArtBytes = 5 * 1024 * 1024;

/// Persists album art cheaply: an `http(s)` URL is stored as itself, and
/// base64 or raw bytes are written under [directory]. A payload we cannot
/// read is skipped (the caller keeps the previous value) instead of failing
/// the scan.
class AlbumArtStore {
  AlbumArtStore(this.directory);

  /// Null skips writing bytes. URLs are still returned.
  final Directory? directory;

  /// Returns the string to save on the track.
  ///
  /// A null [raw] means the server sent no art, so the result is null and a
  /// previously written file is deleted. When [raw] is present but cannot be
  /// stored, [previous] is returned unchanged.
  Future<String?> persist(
    Object? raw, {
    required String cacheKey,
    String? previous,
  }) async {
    if (raw == null) {
      await _deleteOwned(previous);
      return null;
    }
    final String? stored;
    try {
      stored = await _store(raw, cacheKey);
    } catch (_) {
      return previous;
    }
    if (stored == null) return previous;
    if (stored != previous) await _deleteOwned(previous);
    return stored;
  }

  Future<String?> _store(Object raw, String cacheKey) async {
    if (raw is Uint8List) return _write(raw, cacheKey);
    if (raw is List<dynamic>) return _write(_bytesFromList(raw), cacheKey);
    if (raw is String) {
      final value = raw.trim();
      if (value.isEmpty) return null;
      if (value.startsWith('http://') || value.startsWith('https://')) {
        return value;
      }
      return _write(_decodeBase64(value), cacheKey);
    }
    return null;
  }

  Uint8List? _bytesFromList(List<dynamic> raw) {
    if (raw.isEmpty) return null;
    final bytes = Uint8List(raw.length);
    for (var i = 0; i < raw.length; i++) {
      final Object? element = raw[i] as Object?;
      if (element is int && element >= 0 && element <= 255) {
        bytes[i] = element;
        continue;
      }
      return null;
    }
    return bytes;
  }

  Uint8List? _decodeBase64(String value) {
    var payload = value;
    if (payload.startsWith('data:')) {
      final comma = payload.indexOf(',');
      if (comma < 0) return null;
      final header = payload.substring(0, comma).toLowerCase();
      if (!header.contains('base64')) return null;
      payload = payload.substring(comma + 1);
    }
    payload = payload.replaceAll(RegExp(r'\s+'), '');
    if (payload.length < 8) return null;
    final standard = payload.contains('-') || payload.contains('_')
        ? payload.replaceAll('-', '+').replaceAll('_', '/')
        : payload;
    if (!RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(standard)) return null;
    try {
      return base64Decode(base64.normalize(standard));
    } catch (_) {
      return null;
    }
  }

  Future<String?> _write(Uint8List? bytes, String cacheKey) async {
    final dir = directory;
    if (dir == null || bytes == null || bytes.isEmpty) return null;
    if (bytes.length > _maxArtBytes) return null;
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, '${_fileStem(cacheKey)}.img'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> _deleteOwned(String? stored) async {
    if (!_owns(stored)) return;
    try {
      final file = File(stored!);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // A leftover cover must not fail the scan.
    }
  }

  bool _owns(String? stored) {
    final dir = directory;
    if (dir == null || stored == null || stored.isEmpty) return false;
    if (stored.startsWith('http://') || stored.startsWith('https://')) {
      return false;
    }
    return p.isWithin(p.normalize(dir.path), p.normalize(stored));
  }
}

String _fileStem(String key) {
  var hash = 0xcbf29ce484222325;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}
