import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/filebrowser_client.dart';
import '../auth/auth_controller.dart';
import '../library/library.dart';

/// A second client for scans and pickers so the browser's source stays put.
FileBrowserClient detachedFileBrowserClient(
  FileBrowserClient origin, {
  String? source,
}) {
  final copy = FileBrowserClient(baseUrl: origin.baseUrl);
  final token = origin.token;
  if (token != null && token.isNotEmpty) copy.adoptToken(token);
  final selected = source ?? origin.source;
  if (selected != null && selected.isNotEmpty) copy.setSource(selected);
  return copy;
}

/// Runs [action] with [source] selected, then restores the previous source.
Future<T> withClientSource<T>(
  FileBrowserClient client,
  String? source,
  Future<T> Function() action,
) async {
  if (source == null || source.isEmpty || client.source == source) {
    return action();
  }
  final previous = client.source;
  client.setSource(source);
  try {
    return await action();
  } finally {
    client.setSource(previous);
  }
}

/// Opens the on-device library on a client the file browser does not use.
class LibraryController extends ChangeNotifier {
  LibraryController({this.auth, LibraryRepository? repository})
      : _repository = repository,
        _ownsRepository = repository == null,
        _ready = repository != null {
    if (repository != null) {
      unawaited(reload());
    } else if (auth != null) {
      unawaited(_open());
    } else {
      _ready = true;
    }
  }

  final AuthController? auth;

  /// False when a caller injected [repository] and still owns its lifetime.
  final bool _ownsRepository;
  MediaLibrary? _library;
  FileBrowserClient? _scanClient;
  LibraryRepository? _repository;
  bool _ready;
  bool _failed = false;
  bool _busy = false;
  bool _disposed = false;
  Future<void>? _closing;
  Future<void>? _reloading;
  List<LibraryRoot> _galleryRoots = const [];
  List<LibraryRoot> _musicRoots = const [];
  List<GalleryAlbum>? _galleryAlbums;
  LibraryKind? _scanKind;
  String? _scanPath;
  LibraryKind? _errorKind;
  String? _scanError;

  bool get ready => _ready;
  bool get failed => _failed;
  bool get busy => _busy;

  /// The library section currently being scanned, while [busy].
  LibraryKind? get scanKind => _scanKind;

  /// Folder path of the scan started by adding a root, while [busy].
  String? get scanPath => _scanPath;
  LibraryRepository? get repository => _repository;
  List<LibraryRoot> get galleryRoots => _galleryRoots;
  List<LibraryRoot> get musicRoots => _musicRoots;

  /// Null until the first album read finishes. The grid reads this directly
  /// so the first frame does not wait on SQLite.
  List<GalleryAlbum>? get galleryAlbums => _galleryAlbums;

  /// Last scan error for [kind], kept until the next scan of that section.
  String? failureFor(LibraryKind kind) {
    if (_errorKind != kind) return null;
    final text = _scanError;
    if (text == null || text.isEmpty) return null;
    return text;
  }

  /// Drives the indexing banner in widget tests without a server walk.
  @visibleForTesting
  void debugApplyScan({
    required bool busy,
    LibraryKind? kind,
    String? path,
    String? error,
  }) {
    _busy = busy;
    _scanKind = busy ? kind : null;
    _scanPath = busy ? path : null;
    _scanError = error;
    _errorKind = error == null || error.isEmpty ? null : kind;
    _notify();
  }

  Future<void> _open() async {
    final browser = auth?.client;
    if (browser == null) {
      _ready = true;
      _notify();
      return;
    }
    try {
      // The scanner switches source. Keep that off the browsing client.
      _scanClient = detachedFileBrowserClient(browser);
      final library = await MediaLibrary.open(_scanClient!);
      if (_disposed) {
        await library.close();
        return;
      }
      _library = library;
      _repository = library.repository;
      await reload();
    } catch (_) {
      _failed = true;
    } finally {
      _ready = true;
      _notify();
    }
  }

  /// Reloads are queued so a later call always observes writes made after
  /// an earlier call started.
  Future<void> reload() {
    final previous = _reloading ?? Future<void>.value();
    final task = previous.catchError((Object _) {}).then((_) => _reloadBody());
    _reloading = task;
    return task;
  }

  Future<void> ensureGalleryAlbums() async {
    final repository = _repository;
    if (repository == null || _disposed) return;
    final albums = await repository.listAlbums();
    if (_disposed) return;
    _galleryAlbums = albums;
    _notify();
  }

  Future<void> _reloadBody() async {
    final repository = _repository;
    if (repository == null || _disposed) return;
    final gallery = await repository.listRoots(kind: LibraryKind.gallery);
    final music = await repository.listRoots(kind: LibraryKind.music);
    if (_disposed) return;
    _galleryRoots = gallery;
    _musicRoots = music;
    _notify();
  }

  Future<void> _syncScanClient() async {
    final current = auth;
    if (current == null) return;
    try {
      await current.ensureFreshSession();
    } catch (_) {}
    final browser = current.client;
    final scan = _scanClient;
    if (browser == null || scan == null || _disposed) return;
    if (browser.baseUrl != scan.baseUrl) {
      await _library?.close();
      _scanClient = detachedFileBrowserClient(browser);
      final library = await MediaLibrary.open(_scanClient!);
      if (_disposed) {
        await library.close();
        return;
      }
      _library = library;
      _repository = library.repository;
      return;
    }
    final token = browser.token;
    if (token != null && token.isNotEmpty) scan.adoptToken(token);
  }

  Future<LibraryRoot?> addRoot({
    required String path,
    required LibraryKind kind,
  }) async {
    final browser = auth?.client;
    final source = browser?.source;
    final library = _library;
    final repository = _repository;
    if (browser == null || source == null || source.isEmpty) return null;
    if (library == null && repository == null) return null;
    _beginScan(kind, path);
    try {
      if (library != null) {
        await _syncScanClient();
        final root = await library.addRoot(
          source: source,
          path: path,
          kind: kind,
        );
        final result = await library.refresh(kind: kind, rootId: root.id);
        _noteIssues(kind, result);
        return root;
      }
      return repository!.addRoot(source: source, path: path, kind: kind);
    } catch (error) {
      _scanError = '$error';
      _errorKind = kind;
      rethrow;
    } finally {
      await _finishScan(kind);
    }
  }

  Future<void> removeRoot(int id) async {
    final library = _library;
    if (library != null) {
      await library.removeRoot(id);
    } else {
      await _repository?.removeRoot(id);
    }
    await reload();
  }

  Future<void> refreshKind(LibraryKind kind) async {
    final library = _library;
    _beginScan(kind, null);
    try {
      if (library != null) {
        await _syncScanClient();
        final result = await library.refresh(kind: kind);
        _noteIssues(kind, result);
      }
    } catch (error) {
      _scanError = '$error';
      _errorKind = kind;
      rethrow;
    } finally {
      await _finishScan(kind);
    }
  }

  void _beginScan(LibraryKind kind, String? path) {
    _busy = true;
    _scanKind = kind;
    _scanPath = path;
    _scanError = null;
    _errorKind = null;
    _notify();
  }

  void _noteIssues(LibraryKind kind, ScanResult result) {
    if (result.issues.isEmpty) return;
    _scanError = result.issues.map((issue) => issue.message).join('\n');
    _errorKind = kind;
  }

  /// Clears the busy flag only after roots and, for the gallery, albums have
  /// been read, so the empty state is not shown for the duration of that read.
  Future<void> _finishScan(LibraryKind kind) async {
    try {
      await reload();
      if (kind == LibraryKind.gallery) await ensureGalleryAlbums();
    } finally {
      _busy = false;
      _scanKind = null;
      _scanPath = null;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Closes the database. Safe to call more than once.
  Future<void> close() {
    _disposed = true;
    return _closing ??= _closeResources();
  }

  Future<void> _closeResources() async {
    final library = _library;
    if (library != null) {
      await library.close();
      return;
    }
    await _repository?.close();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsRepository) unawaited(close());
    super.dispose();
  }
}
