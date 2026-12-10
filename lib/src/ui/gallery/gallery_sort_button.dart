import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// Switches the gallery between newest-first and oldest-first.
class GallerySortButton extends StatelessWidget {
  const GallerySortButton({
    super.key,
    required this.newestFirst,
    required this.onPressed,
  });

  final bool newestFirst;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return IconButton(
      tooltip: newestFirst ? loc.gallerySortNewest : loc.gallerySortOldest,
      onPressed: onPressed,
      icon: Icon(newestFirst ? Icons.arrow_downward : Icons.arrow_upward),
    );
  }
}
