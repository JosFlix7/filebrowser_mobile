import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../api/models.dart';
import '../batch_ops.dart';
import '../error_display.dart';

/// Where a gallery selection should move or copy.
enum GalleryDestination { album, server }

Future<GalleryDestination?> askGalleryDestination(BuildContext context) {
  final loc = AppLocalizations.of(context);
  return showModalBottomSheet<GalleryDestination>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_album_outlined),
            title: Text(loc.galleryAnotherAlbum),
            onTap: () => Navigator.pop(ctx, GalleryDestination.album),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open),
            title: Text(loc.galleryChooseOnServer),
            onTap: () => Navigator.pop(ctx, GalleryDestination.server),
          ),
        ],
      ),
    ),
  );
}

/// Same conflict choices the file manager uses for a batch transfer.
Future<ConflictChoice?> askTransferConflict(
  BuildContext context,
  FbResource item, {
  required ConflictChoice? remembered,
  required void Function(ConflictChoice choice) remember,
}) async {
  if (remembered != null) return remembered;
  final loc = AppLocalizations.of(context);
  var applyAll = false;
  final choice = await showDialog<ConflictChoice>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(loc.conflictTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(loc.conflictBody(item.name)),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: applyAll,
              onChanged: (value) => setLocal(() => applyAll = value ?? false),
              title: Text(loc.conflictApplyToAll),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(loc.actionCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ConflictChoice.skip),
            child: Text(loc.actionSkip),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ConflictChoice.keepBoth),
            child: Text(loc.actionKeepBoth),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ConflictChoice.overwrite),
            child: Text(loc.actionOverwrite),
          ),
        ],
      ),
    ),
  );
  if (applyAll && choice != null) remember(choice);
  return choice;
}

void showBatchSummary(
  ScaffoldMessengerState messenger,
  AppLocalizations loc,
  TransferOp op,
  BatchResult result,
) {
  final verb =
      op == TransferOp.move ? loc.browserVerbMoved : loc.browserVerbCopied;
  if (result.failures.isNotEmpty) {
    showErrorSnackBar(
      messenger,
      loc.browserBatchFailedSummary(
        verb,
        result.succeeded,
        result.skipped,
        result.failures.length,
        result.failures.map((failure) => '${failure.item.name}: ${failure.error}').join('\n'),
      ),
    );
    return;
  }
  if (result.aborted) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          loc.browserBatchCancelledSummary(verb, result.succeeded, result.skipped),
        ),
      ),
    );
    return;
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        loc.browserBatchDoneSummary(
          verb,
          result.succeeded,
          result.skipped > 0 ? loc.browserSkippedSuffix(result.skipped) : '',
        ),
      ),
    ),
  );
}
