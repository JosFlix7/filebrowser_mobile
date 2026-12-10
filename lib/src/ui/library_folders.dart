import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../auth/auth_controller.dart';
import '../library/library.dart';
import '../library/library_paths.dart';
import 'destination_picker.dart';
import 'error_display.dart';
import 'library_controller.dart';

/// Picks one or more server folders and indexes them.
Future<void> addLibraryFolders(BuildContext context, LibraryKind kind) async {
  final auth = context.read<AuthController>();
  final library = context.read<LibraryController>();
  final browser = auth.client;
  if (browser == null) return;
  final loc = AppLocalizations.of(context);
  var again = true;
  while (again) {
    if (!context.mounted) return;
    final path = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => DestinationPicker(
          client: detachedFileBrowserClient(browser),
          title: loc.libraryAddFolders,
          confirmLabel: loc.libraryUseFolder,
          canCreate: auth.user?.canCreate ?? false,
        ),
      ),
    );
    if (path == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await library.addRoot(path: path, kind: kind);
    } catch (error) {
      if (!context.mounted) return;
      showErrorSnackBar(messenger, '$error');
      return;
    }
    if (!context.mounted) return;
    final failure = library.failureFor(kind);
    if (failure != null) showErrorSnackBar(messenger, failure);
    final more = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.libraryAddAnotherTitle),
        content: Text(loc.libraryAddAnotherBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(loc.actionDone),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(loc.libraryAddAnother),
          ),
        ],
      ),
    );
    again = more ?? false;
  }
}

/// Full-page progress while a folder is being indexed and there is nothing
/// else to show.
class LibraryIndexing extends StatelessWidget {
  const LibraryIndexing({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact progress row kept above a library that already has items.
class LibraryScanBanner extends StatelessWidget {
  const LibraryScanBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}

/// Scan failure kept on screen after the progress indicator is gone.
class LibraryFailureNotice extends StatelessWidget {
  const LibraryFailureNotice({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: scheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Label for an in-progress scan of [kind]. A chosen folder is named;
/// a refresh of everything already indexed uses the generic updating line.
String libraryScanMessage(
  AppLocalizations loc,
  LibraryController library,
  LibraryKind kind,
) {
  if (library.busy && library.scanKind == kind) {
    final path = library.scanPath;
    if (path != null && path.isNotEmpty) {
      return loc.libraryIndexingFolder(pathBaseName(path));
    }
  }
  return loc.libraryScanning;
}

class LibraryEmpty extends StatelessWidget {
  const LibraryEmpty({
    super.key,
    required this.message,
    required this.hint,
    required this.onAdd,
  });

  final String message;
  final String hint;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.create_new_folder_outlined),
                label: Text(loc.libraryAddFolders),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LibraryRootsPage extends StatelessWidget {
  const LibraryRootsPage({super.key, required this.kind});

  final LibraryKind kind;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final library = context.watch<LibraryController>();
    final roots =
        kind == LibraryKind.gallery ? library.galleryRoots : library.musicRoots;
    return Scaffold(
      appBar: AppBar(
        title: Text(loc.libraryManageFolders),
        actions: [
          IconButton(
            tooltip: loc.libraryAddFolders,
            onPressed: () => addLibraryFolders(context, kind),
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          if (library.busy && library.scanKind == kind)
            LibraryScanBanner(
              message: libraryScanMessage(loc, library, kind),
            ),
          if (library.failureFor(kind) case final failure?)
            LibraryFailureNotice(message: failure),
          Expanded(
            child: ListView.builder(
              itemCount: roots.length,
              itemBuilder: (context, index) {
                final root = roots[index];
                return ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(pathBaseName(root.path)),
                  subtitle: Text(root.path),
                  trailing: IconButton(
                    tooltip: loc.actionDelete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _remove(context, root),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, LibraryRoot root) async {
    final loc = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.libraryRemoveFolderTitle(root.path)),
        content: Text(loc.libraryRemoveFolderBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(loc.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(loc.actionDelete),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await context.read<LibraryController>().removeRoot(root.id);
  }
}
