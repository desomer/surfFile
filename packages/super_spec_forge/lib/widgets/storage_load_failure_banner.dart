/// Bandeau signalant les fichiers illisibles du workspace
/// ([StorageLoadFailureBanner]).
library;

import 'package:material_ui/material_ui.dart';

import '../services/spec_store_load_guard.dart';

/// Nomme les fichiers en cause et propose de recharger le workspace.
class StorageLoadFailureBanner extends StatelessWidget {
  /// Crée le bandeau de [failures].
  const StorageLoadFailureBanner({
    required this.failures,
    required this.onReload,
    super.key,
  });

  /// Chargements échoués, non vide.
  final List<SpecStorageLoadFailure> failures;

  /// Recharge le workspace ; `null` pendant une génération ou une sauvegarde.
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onErrorContainer;
    return Material(
      key: const ValueKey('storage-load-failure-banner'),
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          spacing: 8,
          children: [
            Icon(Icons.warning_amber_rounded, size: 18, color: foreground),
            Expanded(
              child: Text(
                'Contenu illisible, verrouillé pour protéger vos fichiers. '
                'Corrigez-le, puis rechargez.\n'
                '${failures.map((f) => f.description).join('\n')}',
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: foreground),
              ),
            ),
            TextButton(
              key: const ValueKey('storage-load-failure-reload'),
              style: TextButton.styleFrom(foregroundColor: foreground),
              onPressed: onReload,
              child: const Text('Recharger'),
            ),
          ],
        ),
      ),
    );
  }
}
